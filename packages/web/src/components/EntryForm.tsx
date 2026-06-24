import React, { useEffect, useState } from 'react';
import type { PricingRule, ServiceType, VehicleCategory } from '@carwash/shared';
type Props = {
  authorizedFetch: (path: string, init?: RequestInit) => Promise<Response>;
  pricing: PricingRule[];
  onCreated: () => void;
};

export function EntryForm({ authorizedFetch, pricing, onCreated }: Props) {
  const [formData, setFormData] = useState({
    carNumber: '',
    name: '',
    phone: '',
    category: 'Hatchback' as VehicleCategory,
    serviceType: 'Full Wash' as ServiceType,
    deadlineTime: '',
    remarks: '',
  });
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    const now = new Date();
    now.setHours(now.getHours() + 1);
    const timeString = now.toTimeString().slice(0, 5);
    setFormData((prev) => ({ ...prev, deadlineTime: timeString }));
  }, []);

  const resolvedPrice =
    pricing.find((r) => r.vehicleCategory === formData.category && r.serviceType === formData.serviceType)?.price ??
    pricing.find((r) => r.vehicleCategory === formData.category && r.isActive)?.price ??
    null;

  const handleCarNumberChange = (e: React.ChangeEvent<HTMLInputElement>) => {
    let value = e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (value.length > 2) value = value.slice(0, 2) + '-' + value.slice(2);
    if (value.length > 5) value = value.slice(0, 5) + '-' + value.slice(5);
    if (value.length > 8) value = value.slice(0, 8) + '-' + value.slice(8);
    if (value.length > 13) value = value.slice(0, 13);
    setFormData((prev) => ({ ...prev, carNumber: value }));
  };

  const handleChange = (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement>) => {
    const { name, value } = e.target;
    setFormData((prev) => ({
      ...prev,
      [name]: name === 'category' ? (value as VehicleCategory) : name === 'serviceType' ? (value as ServiceType) : value,
    }));
  };

  const lookupPlate = async (manualPlate: string | null = null) => {
    const plate = manualPlate ?? formData.carNumber;
    if (!/^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$/.test(plate)) return;

    try {
      const res = await authorizedFetch(`/api/v1/customers/lookup?plateNumber=${encodeURIComponent(plate)}`);
      if (!res.ok) return;
      const hit = (await res.json()) as {
        customer?: { name?: string; phone?: string };
        vehicle?: { category?: VehicleCategory };
      };
      if (!hit?.customer && !hit?.vehicle) return;
      setFormData((prev) => ({
        ...prev,
        ...(hit.customer?.name !== undefined ? { name: hit.customer!.name ?? '' } : {}),
        ...(hit.customer?.phone !== undefined ? { phone: hit.customer!.phone ?? '' } : {}),
        ...(hit.vehicle?.category ? { category: hit.vehicle.category } : {}),
        carNumber: plate,
      }));
    } catch {
      /* optional lookup */
    }
  };

  const scanFromFile = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const f = e.target.files?.[0];
    e.target.value = '';
    if (!f) return;
    setLoading(true);
    try {
      const base64 = await new Promise<string>((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => {
          const r = reader.result as string;
          const i = r.indexOf(',');
          resolve(i >= 0 ? r.slice(i + 1) : r);
        };
        reader.onerror = () => reject(reader.error);
        reader.readAsDataURL(f);
      });

      const res = await authorizedFetch('/api/v1/plates/recognize', {
        method: 'POST',
        body: JSON.stringify({ imageBase64: base64 }),
      });
      const data = (await res.json()) as {
        plate?: string;
        inferredCategory?: VehicleCategory;
        inferredMakeModel?: string;
      };

      if (!res.ok || !data.plate) {
        alert('No plate recognised. Try a clearer photo.');
        setLoading(false);
        return;
      }

      let mappedCategory = formData.category;
      if (data.inferredCategory) mappedCategory = data.inferredCategory;
      const mm = String(data.inferredMakeModel ?? '').trim();
      const newRemarks = mm;

      const plate = normalizePlateUpper(data.plate);
      setFormData((prev) => ({
        ...prev,
        carNumber: plate,
        category: mappedCategory,
        remarks: newRemarks || prev.remarks,
      }));
      await lookupPlate(plate);
    } catch (err: unknown) {
      alert(`Scan failed: ${err instanceof Error ? err.message : String(err)}`);
    }
    setLoading(false);
  };

  function normalizePlateUpper(raw: string): string {
    let s = raw.toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (s.length > 2) s = s.slice(0, 2) + '-' + s.slice(2);
    if (s.length > 5) s = s.slice(0, 5) + '-' + s.slice(5);
    if (s.length > 8) s = s.slice(0, 8) + '-' + s.slice(8);
    return s.slice(0, 13);
  }

  const validate = () => {
    if (!/^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$/.test(formData.carNumber.trim())) {
      alert('Please enter a valid Vehicle Number (e.g., KL-10-BK-7864)');
      return false;
    }
    const phone = formData.phone.trim();
    if (phone && !/^\d{10}$/.test(phone)) {
      alert('Phone number must be exactly 10 digits when provided.');
      return false;
    }
    return true;
  };

  const handleSubmit = async () => {
    if (!validate()) return;
    setLoading(true);
    try {
      const body = {
        plateNumber: formData.carNumber.trim(),
        vehicleCategory: formData.category,
        serviceType: formData.serviceType,
        customerName: formData.name.trim() || undefined,
        customerPhone: formData.phone.trim() || undefined,
        remarks: formData.remarks.trim() || undefined,
        deliveryDeadlineTime: formData.deadlineTime || undefined,
      };
      const res = await authorizedFetch('/api/v1/washes', {
        method: 'POST',
        body: JSON.stringify(body),
      });
      const j = (await res.json().catch(() => ({}))) as { message?: string };
      if (!res.ok) {
        alert(j.message ?? 'Could not create wash');
        setLoading(false);
        return;
      }
      alert('Success! Added to Queue.');
      onCreated();
      setFormData((prev) => ({
        ...prev,
        carNumber: '',
        name: '',
        phone: '',
        remarks: '',
      }));
    } catch (err: unknown) {
      alert(`Error: ${err instanceof Error ? err.message : String(err)}`);
    }
    setLoading(false);
  };

  return (
    <div className="glass-panel">
      <h2 style={{ marginBottom: '0.5rem' }}>New Entry</h2>

      <div className="grid-cols-2">
        <div className="input-group">
          <label>Vehicle Number</label>
          <div style={{ display: 'flex', gap: '0.5rem', alignItems: 'stretch' }}>
            <input
              name="carNumber"
              value={formData.carNumber}
              onChange={handleCarNumberChange}
              onBlur={() => lookupPlate()}
              placeholder="KL-10-BK-7864"
              style={{ flex: 1 }}
            />
            <label
              className="btn btn-primary"
              title="Pick photo"
              style={{ width: '45px', minWidth: '45px', padding: 0, borderRadius: '12px', margin: 0, cursor: 'pointer' }}
            >
              <input type="file" accept="image/*" capture="environment" onChange={scanFromFile} style={{ display: 'none' }} />
              <svg viewBox="0 0 24 24" width="20" height="20" fill="currentColor">
                <path d="M4 4h3V2H4c-1.1 0-2 .9-2 2v3h2V4zm16 0h-3v2h3v3h2V4c0-1.1-.9-2-2-2zM4 20h3v2H4c-1.1 0-2-.9-2-2v-3h2v3zm16 0h-3v-2h3v-3h2v3c0 1.1-.9 2-2 2zM12 9c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3zm0 4.5c-.83 0-1.5-.67-1.5-1.5s.67-1.5 1.5-1.5 1.5.67 1.5 1.5-.67 1.5-1.5 1.5z" />
              </svg>
            </label>
          </div>
        </div>
        <div className="input-group">
          <label>Total Amount (₹)</label>
          <input
            value={resolvedPrice ?? ''}
            readOnly
            placeholder={resolvedPrice === null ? 'Pricing…' : ''}
            style={{ fontWeight: 'bold', fontSize: '1.2rem', color: 'var(--success)', textAlign: 'center' }}
          />
        </div>
      </div>

      <div className="grid-cols-2">
        <div className="input-group">
          <label>Customer Name</label>
          <input name="name" value={formData.name} onChange={handleChange} placeholder="John Doe" />
        </div>
        <div className="input-group">
          <label>Phone (optional — WhatsApp pickup alert)</label>
          <input
            name="phone"
            value={formData.phone}
            onChange={handleChange}
            placeholder="10-digit mobile"
            maxLength={10}
            type="tel"
          />
        </div>
      </div>

      <div className="grid-cols-2">
        <div className="input-group">
          <label>Category</label>
          <select name="category" value={formData.category} onChange={handleChange}>
            <option value="Hatchback">Hatchback</option>
            <option value="2-Wheeler">2-Wheeler</option>
            <option value="Sedan">Sedan</option>
            <option value="SUV">SUV</option>
            <option value="MPV">MPV</option>
          </select>
        </div>
        <div className="input-group">
          <label>Service Type</label>
          <select name="serviceType" value={formData.serviceType} onChange={handleChange}>
            <option value="Full Wash">Full Wash</option>
            <option value="Body Wash">Body Wash</option>
          </select>
        </div>
      </div>

      <div className="input-group">
        <label>Remarks (Vehicle Model)</label>
        <input name="remarks" value={formData.remarks} onChange={handleChange} placeholder="e.g. Swift, Activa 5G" />
      </div>

      <div className="input-group">
        <label>Delivery By</label>
        <input type="time" name="deadlineTime" value={formData.deadlineTime} onChange={handleChange} style={{ fontWeight: 'bold', textAlign: 'center' }} />
      </div>

      <div style={{ marginTop: '0.5rem' }}>
        <button type="button" className="btn btn-primary" onClick={() => handleSubmit()} disabled={loading}>
          {loading ? 'Processing...' : 'ADD TO QUEUE'}
        </button>
      </div>
    </div>
  );
}
