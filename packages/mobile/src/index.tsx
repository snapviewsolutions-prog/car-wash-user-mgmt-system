import React, { useCallback, useEffect, useState } from 'react';
import {
  StyleSheet,
  Text,
  View,
  TextInput,
  TouchableOpacity,
  ScrollView,
  SafeAreaView,
  ActivityIndicator,
  Alert,
  Platform,
  Linking,
} from 'react-native';
import { registerRootComponent } from 'expo';
import {
  ROLE_HIERARCHY,
  type Role,
  type VehicleCategory,
  type ServiceType,
  type WashRecord,
  buildTreatmentCompleteWhatsAppLink,
  isNotifyableCustomerPhone,
} from '@carwash/shared';
import { tokens } from '@carwash/design-tokens';
import { INSTALL_KEYS, secureGet, secureSet } from './secureStore';
import { sealSessionTokens, clearSealedSession } from './lock/pinVault';
import type { ReleasedSession } from './lock/sessionVault';
import {
  persistInstallationConfig,
  type InstallationConfig,
} from './config/installationConfig';
import { SupervisorNavigator } from './supervisor/SupervisorNavigator';
import { EntrySegmentCapture } from './entry/EntrySegmentCapture';

const MOCK_PLATE_IMAGE_B64 =
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M/wHwADBQAJ/l8J8QAAAABJRU5ErkJggg==';


function formatLoginError(e: unknown, baseUrl: string): string {
  if (e instanceof Error && e.message === 'network') {
    return `Cannot reach the API at ${baseUrl}. Check discovery profile and network.`;
  }
  return e instanceof Error ? e.message : String(e);
}

class SecureStoreMock {
  async setItem(key: string, value: string): Promise<void> {
    await secureSet(key, value);
  }
  async getItem(key: string): Promise<string | null> {
    return secureGet(key);
  }
}
const secureStore = new SecureStoreMock();

export interface OfflineOperation {
  url: string;
  method: 'POST' | 'PUT';
  body: Record<string, unknown>;
}

class SyncQueueManager {
  private memory: OfflineOperation[] = [];

  async enqueue(op: OfflineOperation): Promise<void> {
    this.memory.push(op);
  }

  async drainOne(): Promise<OfflineOperation | null> {
    return this.memory.shift() ?? null;
  }

  pendingCount(): number {
    return this.memory.length;
  }
}

const syncQueue = new SyncQueueManager();

function roleAtLeast(role: Role, min: Role) {
  return ROLE_HIERARCHY.indexOf(role) >= ROLE_HIERARCHY.indexOf(min);
}

function parseJwtUnsafe(token: string): {
  role?: Role;
  customerId?: string;
  tenantId?: string;
} {
  try {
    const [, segment] = token.split('.');
    if (!segment) return {};
    const b64 = segment.replace(/-/g, '+').replace(/_/g, '/');
    const padded = b64.padEnd(Math.ceil(b64.length / 4) * 4, '=');
    if (typeof globalThis.atob !== 'function') return {};
    const json = decodeURIComponent(
      [...globalThis.atob(padded)]
        .map((c: string) => `%${(`00${c.charCodeAt(0).toString(16)}`).slice(-2)}`)
        .join(''),
    );
    return JSON.parse(json || '{}');
  } catch {
    return {};
  }
}

type QueueWash = WashRecord & { customerPhone?: string };

export function MainApp({
  apiBaseUrl,
  initialSession = null,
  onSessionChange,
  installConfig,
  onInstallConfigPatch,
}: {
  apiBaseUrl: string;
  initialSession?: ReleasedSession | null;
  onSessionChange?: (session: ReleasedSession | null) => void;
  installConfig?: InstallationConfig;
  onInstallConfigPatch?: (config: InstallationConfig) => void;
}) {
  const [authToken, setAuthToken] = useState<string | null>(initialSession?.accessToken ?? null);
  const [refreshTokenVal, setRefreshTokenVal] = useState<string | null>(initialSession?.refreshToken ?? null);
  const [email, setEmail] = useState('agent@demo.carwash.local');
  const [password, setPassword] = useState('password123');
  const [pin, setPin] = useState('');
  const [loading, setLoading] = useState(false);
  const [tab, setTab] = useState<'entry' | 'queue' | 'admin'>('entry');
  const [isOnline, setIsOnline] = useState(true);

  const [plate, setPlate] = useState('');
  const [category, setCategory] = useState<VehicleCategory>('Hatchback');
  const [service, setService] = useState<ServiceType>('Full Wash');
  const [customerName, setCustomerName] = useState('');
  const [customerPhone, setCustomerPhone] = useState('');
  const [remarks, setRemarks] = useState('');
  const [deliveryHHMM, setDeliveryHHMM] = useState('');

  const [queue, setQueue] = useState<QueueWash[]>([]);
  const [whatsAppApiEnabled, setWhatsAppApiEnabled] = useState(false);
  const [reportText, setReportText] = useState('');
  const [supervisorWashId, setSupervisorWashId] = useState<string | null>(null);
  const [entryWashId, setEntryWashId] = useState<string | null>(null);
  const [entryCustomerId, setEntryCustomerId] = useState<string | null>(null);

  const analyzePlateEnabled = installConfig?.analyzePlateEnabled === true;
  const analyzeBodyEnabled = installConfig?.analyzeBodyEnabled === true;

  const role = (authToken ? parseJwtUnsafe(authToken).role : 'SERVICE_AGENT') as Role;

  const normalizePlate = useCallback((v: string) => {
    let s = v.toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (s.length > 2) s = `${s.slice(0, 2)}-${s.slice(2)}`;
    if (s.length > 5) s = `${s.slice(0, 5)}-${s.slice(5)}`;
    if (s.length > 8) s = `${s.slice(0, 8)}-${s.slice(8)}`;
    return s.slice(0, 13);
  }, []);

  const authFetch = useCallback(
    async (path: string, init: RequestInit = {}) => {
      const headers = new Headers(init.headers ?? {});
      if (authToken) headers.set('Authorization', `Bearer ${authToken}`);
      if (init.body && typeof init.body === 'string' && !headers.has('Content-Type')) {
        headers.set('Content-Type', 'application/json');
      }
      try {
        const res = await fetch(`${apiBaseUrl}${path}`, { ...init, headers });
        setIsOnline(true);
        if (res.status === 401 && refreshTokenVal) {
          const rr = await fetch(`${apiBaseUrl}/api/v1/auth/refresh`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ refreshToken: refreshTokenVal }),
          });
          if (rr.ok) {
            const j = await rr.json();
            setAuthToken(j.accessToken);
            await sealSessionTokens(j.accessToken, refreshTokenVal ?? '');
            onSessionChange?.({ accessToken: j.accessToken, refreshToken: refreshTokenVal ?? '' });
            headers.set('Authorization', `Bearer ${j.accessToken}`);
            return fetch(`${apiBaseUrl}${path}`, { ...init, headers });
          }
        }
        return res;
      } catch {
        setIsOnline(false);
        throw new Error('network');
      }
    },
    [authToken, refreshTokenVal],
  );

  const loadMessagingCapabilities = useCallback(async () => {
    if (!authToken) return;
    try {
      const res = await authFetch('/api/v1/messaging/capabilities');
      if (!res.ok) return;
      const j = (await res.json()) as { whatsAppApi?: boolean };
      setWhatsAppApiEnabled(Boolean(j.whatsAppApi));
    } catch {
      /* offline */
    }
  }, [authFetch, authToken]);

  const loadQueue = useCallback(async () => {
    if (!authToken) return;
    try {
      const res = await authFetch('/api/v1/washes/queue?page=1&pageSize=50');
      if (!res.ok) return;
      const j = await res.json();
      setQueue(j.data ?? []);
    } catch {
      /* offline */
    }
  }, [authFetch, authToken]);

  useEffect(() => {
    if (!authToken) return undefined;
    void loadMessagingCapabilities();
    void loadQueue();
    const id = setInterval(loadQueue, 4000);
    return () => clearInterval(id);
  }, [authToken, loadQueue, loadMessagingCapabilities]);

  const saveSession = async (accessToken: string, refresh: string) => {
    setAuthToken(accessToken);
    setRefreshTokenVal(refresh);
    await sealSessionTokens(accessToken, refresh);
    onSessionChange?.({ accessToken, refreshToken: refresh });

    if (installConfig) {
      const claims = parseJwtUnsafe(accessToken);
      const next: InstallationConfig = {
        ...installConfig,
        customerId: claims.customerId ?? installConfig.customerId,
        tenantId: claims.tenantId ?? installConfig.tenantId,
      };
      if (next.customerId && next.tenantId) {
        await persistInstallationConfig(next);
        onInstallConfigPatch?.(next);
        await secureSet(INSTALL_KEYS.deviceEnrolled, '1');
      }
    }
  };

  const loginEmail = async () => {
    setLoading(true);
    try {
      const res = await fetch(`${apiBaseUrl}/api/v1/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email, password }),
      });
      const j = await res.json();
      if (!res.ok) throw new Error(j.message || 'login failed');
      await saveSession(j.accessToken, j.refreshToken);
    } catch (e: unknown) {
      Alert.alert('Login', formatLoginError(e, apiBaseUrl));
    } finally {
      setLoading(false);
    }
  };

  const loginPin = async () => {
    setLoading(true);
    try {
      const res = await fetch(`${apiBaseUrl}/api/v1/auth/kiosk`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ accessPin: pin }),
      });
      const j = await res.json();
      if (!res.ok) throw new Error(j.message || 'PIN failed');
      await saveSession(j.accessToken, j.refreshToken);
    } catch (e: unknown) {
      Alert.alert('PIN', formatLoginError(e, apiBaseUrl));
    } finally {
      setLoading(false);
    }
  };

  const flushOffline = async () => {
    if (!authToken || !isOnline) {
      Alert.alert('Sync', !isOnline ? 'Still offline' : 'Not authenticated');
      return;
    }
    let synced = 0;
    while (syncQueue.pendingCount() > 0) {
      const op = await syncQueue.drainOne();
      if (!op) break;
      const res = await authFetch(op.url, { method: op.method, body: JSON.stringify(op.body) });
      if (!res.ok) {
        Alert.alert('Sync', `Failed ${res.status}`);
        return;
      }
      synced++;
    }
    Alert.alert('Sync', synced ? `Sent ${synced}` : 'Nothing queued');
    void loadQueue();
  };

  const createWashOnline = async (
    body: Record<string, unknown>,
  ): Promise<{ washId: string; customerId: string } | null> => {
    if (!isOnline) {
      await syncQueue.enqueue({ url: '/api/v1/washes', method: 'POST', body });
      Alert.alert('Offline', `${syncQueue.pendingCount()} ops queued — sync to capture segments`);
      return null;
    }
    const res = await authFetch('/api/v1/washes', {
      method: 'POST',
      body: JSON.stringify(body),
    });
    if (!res.ok) {
      const j = await res.json().catch(() => ({}));
      Alert.alert('Error', typeof j.message === 'string' ? j.message : 'Create failed');
      return null;
    }
    const wash = (await res.json()) as WashRecord;
    void loadQueue();
    return { washId: wash.washId, customerId: wash.customerId };
  };

  const submitEntry = async () => {
    if (!plate) {
      Alert.alert('Plate required');
      return;
    }

    const body: Record<string, unknown> = {
      plateNumber: plate,
      vehicleCategory: category,
      serviceType: service,
      customerName: customerName || undefined,
      customerPhone: customerPhone || undefined,
      remarks: remarks || undefined,
    };
    if (deliveryHHMM.trim()) body.deliveryDeadlineTime = deliveryHHMM.trim();

    const created = await createWashOnline(body);
    if (created) {
      setEntryWashId(created.washId);
      setEntryCustomerId(created.customerId);
      setPlate('');
      setCustomerName('');
      setCustomerPhone('');
      setDeliveryHHMM('');
    }
  };

  const lookupPlateBlur = async () => {
    if (!/^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$/.test(plate)) return;
    try {
      const res = await authFetch(`/api/v1/customers/lookup?plateNumber=${encodeURIComponent(plate)}`);
      if (!res.ok) return;
      const hit = await res.json();
      if (!hit?.customer) return;
      setCustomerName(hit.customer.name ?? '');
      setCustomerPhone(hit.customer.phone ?? '');
      if (hit.vehicle?.category) setCategory(hit.vehicle.category as VehicleCategory);
    } catch {
      /* noop */
    }
  };

  const scanPlateDemo = async () => {
    if (!authToken) {
      Alert.alert('Auth required');
      return;
    }
    setLoading(true);
    try {
      const res = await authFetch('/api/v1/plates/recognize', {
        method: 'POST',
        body: JSON.stringify({ imageBase64: MOCK_PLATE_IMAGE_B64 }),
      });
      const j = await res.json();
      const pl = normalizePlate(String(j.plate ?? ''));
      setPlate(pl);
      if (j.inferredCategory) setCategory(j.inferredCategory as VehicleCategory);
      if (j.inferredMakeModel) setRemarks(String(j.inferredMakeModel));

      if (/^[A-Z]{2}-[0-9]{2}-[A-Z]{1,2}-[0-9]{1,4}$/.test(pl)) {
        const r = await authFetch(`/api/v1/customers/lookup?plateNumber=${encodeURIComponent(pl)}`);
        if (r.ok) {
          const hit = await r.json();
          if (hit?.customer) {
            setCustomerName(hit.customer.name ?? '');
            setCustomerPhone(hit.customer.phone ?? '');
            if (hit.vehicle?.category) setCategory(hit.vehicle.category as VehicleCategory);
          }
        }
      }
    } catch (e: unknown) {
      Alert.alert('Plate', e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  const openWhatsApp = (phone: string, plateNr: string) => {
    const url = buildTreatmentCompleteWhatsAppLink(phone, plateNr);
    if (!url) {
      Alert.alert('WhatsApp', 'Customer phone is missing or invalid.');
      return;
    }
    Linking.openURL(url).catch(() => Alert.alert('WhatsApp', 'Could not open WhatsApp. Is it installed?'));
  };

  const promptWhatsAppPickup = (phone: string, plateNr: string) => {
    if (whatsAppApiEnabled || !isNotifyableCustomerPhone(phone)) return;
    Alert.alert(
      'Notify customer',
      'Open WhatsApp to tell the customer their vehicle is ready for pickup?',
      [
        { text: 'Not now', style: 'cancel' },
        { text: 'Open WhatsApp', onPress: () => openWhatsApp(phone, plateNr) },
      ],
    );
  };

  const putStatus = async (
    washId: string,
    payload: Record<string, unknown>,
    notify?: { phone?: string; plate?: string },
  ) => {
    try {
      if (!isOnline) {
        await syncQueue.enqueue({ url: `/api/v1/washes/${washId}/status`, method: 'PUT', body: payload });
        Alert.alert('Offline', 'Queued');
        return;
      }
      const res = await authFetch(`/api/v1/washes/${washId}/status`, {
        method: 'PUT',
        body: JSON.stringify(payload),
      });
      if (!res.ok) Alert.alert('Error', await res.text());
      else {
        if (payload.status === 'Completed' && notify?.phone && notify.plate) {
          promptWhatsAppPickup(notify.phone, notify.plate);
        }
        void loadQueue();
      }
    } catch {
      Alert.alert('Error', 'Request failed');
    }
  };

  const showDeviceWhatsApp = (phone?: string) =>
    !whatsAppApiEnabled && isNotifyableCustomerPhone(phone);

  const loadReports = async () => {
    if (!roleAtLeast(role, 'SUPERVISOR')) {
      Alert.alert('Reports', 'Needs SUPERVISOR+ (manager@demo…)');
      return;
    }
    const today = new Date().toISOString().slice(0, 10);
    const res = await authFetch(`/api/v1/reports/revenue?startDate=${today}&endDate=${today}`);
    const j = await res.json().catch(() => null);
    setReportText(j ? JSON.stringify(j, null, 2) : 'Failed');
  };

  const styles = sheet;

  if (supervisorWashId && authToken) {
    return (
      <SupervisorNavigator
        apiBaseUrl={apiBaseUrl}
        authToken={authToken}
        washId={supervisorWashId}
        customerId={queue.find((q) => q.washId === supervisorWashId)?.customerId ?? 'cust-demo'}
        initialPlate={queue.find((q) => q.washId === supervisorWashId)?.plateNumber}
        onClose={() => setSupervisorWashId(null)}
      />
    );
  }

  if (!authToken) {
    return (
      <SafeAreaView style={styles.container}>
        <Text style={styles.title}>Outlet mobile</Text>
        <Text style={styles.small}>API: {apiBaseUrl}</Text>
        {Platform.OS === 'android' ? (
          <Text style={styles.small}>Emulator uses 10.0.2.2 → your PC. Dev kiosk PIN: 7864</Text>
        ) : null}
        <TextInput
          style={styles.input}
          placeholder="Email"
          placeholderTextColor={tokens.color.textMuted}
          value={email}
          onChangeText={setEmail}
        />
        <TextInput
          style={styles.input}
          placeholder="Password"
          placeholderTextColor={tokens.color.textMuted}
          secureTextEntry
          value={password}
          onChangeText={setPassword}
        />
        <TouchableOpacity style={styles.button} onPress={loginEmail} disabled={loading}>
          {loading ? <ActivityIndicator color={tokens.color.onPrimary} /> : <Text style={styles.btnText}>Sign in</Text>}
        </TouchableOpacity>

        <Text style={[styles.small, { marginTop: 20 }]}>Kiosk PIN (KIOSK_ACCESS_PIN)</Text>
        <TextInput
          style={styles.input}
          placeholder="PIN"
          placeholderTextColor={tokens.color.textMuted}
          secureTextEntry
          value={pin}
          onChangeText={setPin}
          keyboardType="number-pad"
        />
        <TouchableOpacity style={styles.secondary} onPress={loginPin} disabled={loading}>
          <Text style={styles.secondaryText}>Unlock with PIN</Text>
        </TouchableOpacity>
      </SafeAreaView>
    );
  }

  return (
    <SafeAreaView style={styles.container}>
      <View style={[styles.online, { backgroundColor: isOnline ? tokens.color.success : tokens.color.primaryHover }]}>
        <Text style={styles.onlineTxt}>{isOnline ? 'Online' : 'Offline'}</Text>
        {(syncQueue.pendingCount() > 0 || !isOnline) && (
          <TouchableOpacity style={styles.syncBtn} onPress={flushOffline}>
            <Text style={styles.onlineTxt}>Sync ({syncQueue.pendingCount()})</Text>
          </TouchableOpacity>
        )}
      </View>

      <View style={styles.tabs}>
        {(['entry', 'queue', 'admin'] as const).map((t: 'entry' | 'queue' | 'admin') => (
          <TouchableOpacity key={t} style={[styles.tab, tab === t && styles.tabOn]} onPress={() => setTab(t)}>
            <Text style={[styles.tabText, tab === t && styles.tabTextOn]}>{t}</Text>
          </TouchableOpacity>
        ))}
      </View>

      {tab === 'entry' && (
        <ScrollView contentContainerStyle={styles.scroll}>
          <Text style={styles.label}>Plate</Text>
          <TextInput
            style={styles.input}
            value={plate}
            placeholderTextColor={tokens.color.textMuted}
            onChangeText={(txt: string) => setPlate(normalizePlate(txt))}
            onBlur={lookupPlateBlur}
            autoCapitalize="characters"
            placeholder="KA-03-MY-4123"
          />
          {analyzePlateEnabled ? (
            <TouchableOpacity style={styles.secondary} onPress={scanPlateDemo}>
              <Text style={styles.secondaryText}>Plate scan (stub)</Text>
            </TouchableOpacity>
          ) : (
            <Text style={styles.small}>Plate analysis off — enter plate manually (tenant policy).</Text>
          )}

          {!analyzeBodyEnabled ? (
            <Text style={[styles.small, { marginTop: 8 }]}>
              Body AI off — segment photos are stored for operator reference (7-day retention).
            </Text>
          ) : null}

          <Text style={styles.label}>Customer</Text>
          <TextInput
            placeholderTextColor={tokens.color.textMuted}
            style={styles.input}
            value={customerName}
            onChangeText={setCustomerName}
          />
          <Text style={styles.label}>Phone (optional — WhatsApp pickup alert)</Text>
          <TextInput
            placeholderTextColor={tokens.color.textMuted}
            style={styles.input}
            keyboardType="phone-pad"
            value={customerPhone}
            maxLength={10}
            placeholder="10-digit mobile"
            onChangeText={setCustomerPhone}
          />

          <Text style={styles.label}>Delivery by HH:MM (24h)</Text>
          <TextInput
            placeholderTextColor={tokens.color.textMuted}
            style={styles.input}
            placeholder="14:30"
            value={deliveryHHMM}
            onChangeText={setDeliveryHHMM}
          />

          <Text style={styles.label}>Category</Text>
          <ScrollView horizontal style={{ flexDirection: 'row', marginBottom: 12 }}>
            {(['2-Wheeler', 'Hatchback', 'Sedan', 'SUV', 'MPV'] as VehicleCategory[]).map((c) => (
              <TouchableOpacity key={c} style={[styles.chip, category === c && styles.chipOn]} onPress={() => setCategory(c)}>
                <Text style={[styles.chipTxt, category === c && styles.chipTxtOn]}>{c}</Text>
              </TouchableOpacity>
            ))}
          </ScrollView>

          <Text style={styles.label}>Service</Text>
          <View style={{ flexDirection: 'row', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
            {(['Full Wash', 'Body Wash'] as ServiceType[]).map((s) => (
              <TouchableOpacity key={s} style={[styles.chip, service === s && styles.chipOn]} onPress={() => setService(s)}>
                <Text style={[styles.chipTxt, service === s && styles.chipTxtOn]}>{s}</Text>
              </TouchableOpacity>
            ))}
          </View>

          <TextInput
            placeholderTextColor={tokens.color.textMuted}
            style={[styles.input, { marginBottom: 12 }]}
            value={remarks}
            onChangeText={setRemarks}
            placeholder="Remarks / model"
          />

          <TouchableOpacity style={styles.button} onPress={submitEntry}>
            <Text style={styles.btnText}>Submit wash</Text>
          </TouchableOpacity>

          {entryWashId && entryCustomerId && authToken ? (
            <EntrySegmentCapture
              washId={entryWashId}
              customerId={entryCustomerId}
              authFetch={authFetch}
              isOnline={isOnline}
              onDone={() => {
                setEntryWashId(null);
                setEntryCustomerId(null);
                setTab('queue');
                Alert.alert('OK', 'Wash added — segment captures saved where synced.');
              }}
            />
          ) : null}

          <TouchableOpacity
            style={[styles.secondary, { marginTop: 24 }]}
            onPress={() => {
              void clearSealedSession();
              setAuthToken(null);
              setRefreshTokenVal(null);
              onSessionChange?.(null);
            }}
          >
            <Text style={styles.secondaryText}>Logout</Text>
          </TouchableOpacity>
        </ScrollView>
      )}

      {tab === 'queue' && (
        <ScrollView contentContainerStyle={styles.scroll}>
          {queue.length === 0 ? <Text style={styles.small}>Empty queue</Text> : null}
          {queue.map((q: QueueWash) => (
            <View key={q.washId} style={styles.card}>
              <Text style={styles.title}>{q.plateNumber}</Text>
              <Text style={styles.small}>
                {q.vehicleCategory} · {q.serviceType} · ₹{q.price} · {q.status}{q.deadlineWarning ? ' · deadline ⚠️' : ''}
              </Text>
              <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6, marginTop: 8 }}>
                <TouchableOpacity
                  style={[styles.mini, { backgroundColor: tokens.color.primary }]}
                  onPress={() => setSupervisorWashId(q.washId)}
                >
                  <Text style={[styles.miniTxt, { color: tokens.color.onPrimary }]}>Supervisor</Text>
                </TouchableOpacity>
                {q.status === 'Pending' && (
                  <TouchableOpacity style={styles.mini} onPress={() => void putStatus(q.washId, { status: 'In-Progress' })}>
                    <Text style={styles.miniTxt}>Start</Text>
                  </TouchableOpacity>
                )}
                {q.status !== 'Completed' && q.status !== 'Cancelled' && (
                  <>
                    <TouchableOpacity
                      style={styles.mini}
                      onPress={() =>
                        void putStatus(
                          q.washId,
                          {
                            status: 'Completed',
                            paymentMethod: 'Cash',
                            amountPaid: q.price,
                          },
                          { phone: q.customerPhone, plate: q.plateNumber },
                        )
                      }
                    >
                      <Text style={styles.miniTxt}>Paid cash ₹{q.price}</Text>
                    </TouchableOpacity>
                    <TouchableOpacity
                      style={styles.mini}
                      onPress={() =>
                        void putStatus(
                          q.washId,
                          {
                            status: 'Completed',
                            paymentMethod: 'UPI',
                            amountPaid: q.price,
                          },
                          { phone: q.customerPhone, plate: q.plateNumber },
                        )
                      }
                    >
                      <Text style={styles.miniTxt}>Paid UPI ₹{q.price}</Text>
                    </TouchableOpacity>
                    <TouchableOpacity
                      style={[styles.mini, { backgroundColor: tokens.color.danger }]}
                      onPress={() => void putStatus(q.washId, { status: 'Cancelled' })}
                    >
                      <Text style={styles.miniTxt}>Cancel wash</Text>
                    </TouchableOpacity>
                    <TouchableOpacity
                      style={[styles.mini, { backgroundColor: tokens.color.primaryHover }]}
                      onPress={() => void authFetch(`/api/v1/washes/${q.washId}/notify`, { method: 'POST', body: '{}' }).then(loadQueue)}
                    >
                      <Text style={styles.miniTxt}>Notify SMS</Text>
                    </TouchableOpacity>
                  </>
                )}
                {showDeviceWhatsApp(q.customerPhone) ? (
                  <TouchableOpacity
                    style={[styles.mini, { backgroundColor: tokens.color.success }]}
                    onPress={() => openWhatsApp(q.customerPhone!, q.plateNumber)}
                  >
                    <Text style={styles.miniTxt}>WhatsApp</Text>
                  </TouchableOpacity>
                ) : null}
              </View>
            </View>
          ))}
          <TouchableOpacity style={styles.button} onPress={loadQueue}>
            <Text style={styles.btnText}>Refresh queue</Text>
          </TouchableOpacity>
        </ScrollView>
      )}

      {tab === 'admin' && (
        <ScrollView contentContainerStyle={styles.scroll}>
          <Text style={styles.title}>Admin</Text>
          <TouchableOpacity style={styles.button} onPress={loadReports}>
            <Text style={styles.btnText}>Today's revenue summary</Text>
          </TouchableOpacity>
          <Text selectable style={[styles.small, { marginTop: 12 }]}>{reportText || '(SUPERVISOR+)'}</Text>
          <Text style={[styles.small, { marginTop: 16 }]}>JWT role: {role}</Text>
        </ScrollView>
      )}
    </SafeAreaView>
  );
}

const sheet = StyleSheet.create({
  container: { flex: 1, backgroundColor: tokens.color.background },
  scroll: { padding: tokens.layout.screenHorizontalGutter, paddingBottom: 48 },
  title: { color: tokens.color.textPrimary, fontWeight: '700', fontSize: 20, marginBottom: 6 },
  small: { color: tokens.color.textMuted, fontSize: 13 },
  input: {
    borderWidth: 1,
    borderColor: tokens.color.borderDefault,
    padding: 12,
    marginBottom: 10,
    borderRadius: tokens.radius.input,
    backgroundColor: tokens.color.surfaceElevated,
    color: tokens.color.textPrimary,
  },
  button: {
    backgroundColor: tokens.color.primary,
    padding: 14,
    borderRadius: tokens.radius.button,
    alignItems: 'center',
    marginTop: 4,
  },
  btnText: { color: tokens.color.onPrimary, fontWeight: '700', fontSize: 15 },
  secondary: {
    borderWidth: 1,
    borderColor: tokens.color.textMuted,
    padding: 12,
    borderRadius: tokens.radius.input,
    marginTop: 8,
    alignItems: 'center',
  },
  secondaryText: { color: tokens.color.textPrimary, fontSize: 14 },
  online: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingHorizontal: 12,
    paddingVertical: 8,
  },
  onlineTxt: { color: tokens.color.textPrimary, fontWeight: '600' },
  syncBtn: { paddingHorizontal: 10, paddingVertical: 6, borderRadius: 6, backgroundColor: 'rgba(0,0,0,0.25)' },
  tabs: { flexDirection: 'row', borderBottomWidth: 1, borderBottomColor: tokens.color.borderDefault },
  tab: { flex: 1, paddingVertical: 10, alignItems: 'center' },
  tabOn: { borderBottomWidth: 2, borderBottomColor: tokens.color.primary },
  tabText: { color: tokens.color.textMuted },
  tabTextOn: { color: tokens.color.primary, fontWeight: '700' },
  label: { color: tokens.color.textMuted, marginBottom: 4 },
  chip: {
    paddingHorizontal: 12,
    paddingVertical: 6,
    marginRight: 8,
    borderRadius: 20,
    backgroundColor: tokens.color.surfaceElevated,
    marginBottom: 4,
  },
  chipOn: { backgroundColor: tokens.color.primary },
  chipTxt: { color: tokens.color.textPrimary, fontSize: 14 },
  chipTxtOn: { color: tokens.color.onPrimary, fontWeight: '700' },
  card: {
    padding: 12,
    backgroundColor: tokens.color.surfaceElevated,
    marginBottom: 10,
    borderRadius: tokens.radius.card,
    borderWidth: 1,
    borderColor: tokens.color.borderDefault,
  },
  mini: {
    paddingHorizontal: 10,
    paddingVertical: 8,
    backgroundColor: tokens.color.surfaceCard,
    borderRadius: 8,
    marginRight: 4,
    marginBottom: 4,
  },
  miniTxt: { color: tokens.color.textPrimary, fontSize: 11, fontWeight: '600' },
});
