import { Vehicle } from '@carwash/shared';
import { InMemoryDb, createTimestamp } from '../../repositories/InMemoryDb';

export class VehicleRepository {
  async findById(vehicleId: string): Promise<Vehicle | null> {
    return InMemoryDb.vehicles.get(vehicleId) || null;
  }

  async findByPlate(plateNumber: string): Promise<Vehicle | null> {
    const plateLower = plateNumber.toLowerCase();
    for (const vehicle of InMemoryDb.vehicles.values()) {
      if (vehicle.plateNumber.toLowerCase() === plateLower) {
        return vehicle;
      }
    }
    return null;
  }

  async create(vehicle: Vehicle): Promise<Vehicle> {
    InMemoryDb.vehicles.set(vehicle.vehicleId, vehicle);
    return vehicle;
  }

  async update(vehicleId: string, updates: Partial<Vehicle>): Promise<Vehicle | null> {
    const vehicle = await this.findById(vehicleId);
    if (!vehicle) return null;
    const updated: Vehicle = {
      ...vehicle,
      ...updates,
      updatedAt: createTimestamp(),
    };
    InMemoryDb.vehicles.set(vehicleId, updated);
    return updated;
  }
}
export const vehicleRepositoryInstance = new VehicleRepository();
