import { v4 as uuidv4 } from 'uuid';
import crypto from 'crypto';
import { TreatmentSession } from '@carwash/shared';
import { AuthContext } from '../../middleware/authGuard';
import { AppError } from '../../shared/errors';
import { WashRepository } from '../wash/WashRepository';
import { VehicleProfileService } from '../vehicle-profile/VehicleProfileService';
import { VehicleProfileRepository } from '../vehicle-profile/VehicleProfileRepository';
import { ScratchAssessmentService } from './ScratchAssessmentService';
import { TreatmentRecommendationEngine } from './TreatmentRecommendationEngine';
import { getStorageProvider } from '../../adapters/storage';
import { resolveStorageContext } from '../../services/storageContext';
import { createTimestamp, InMemoryDb } from '../../repositories/InMemoryDb';
import { isDatabaseEnabled, withPgClient } from '../../db/pgPool';
import { auditServiceInstance } from '../audit/AuditService';
export class SupervisorService {
  private washRepository = new WashRepository();
  private vehicleProfiles = new VehicleProfileService();
  private vehicleProfileRepo = new VehicleProfileRepository();
  private scratch = new ScratchAssessmentService();
  private treatmentEngine = new TreatmentRecommendationEngine();

  async bindVehicleToWash(washId: string, plateNumber: string, auth: AuthContext): Promise<{ washId: string; vehicleProfileId: string }> {
    const wash = await this.washRepository.findById(washId);
    if (!wash) throw new AppError(404, 'WASH_RECORD_NOT_FOUND', 'Wash not found.');
    if (wash.outletId !== auth.outletId) {
      throw new AppError(403, 'ISOLATION_VIOLATION', 'Wash belongs to another outlet.');
    }

    let profile = (await this.vehicleProfiles.getByPlate(plateNumber, auth, wash.customerId))
      .profile;
    if (!profile) {
      profile = await this.vehicleProfiles.createPlaceholder(plateNumber, auth, wash.customerId);
    }

    await this.washRepository.update(washId, { vehicleProfileId: profile.profileId });
    return { washId, vehicleProfileId: profile.profileId };
  }

  async runScratchAssessment(washId: string, imageBuffer: Buffer, auth: AuthContext): Promise<TreatmentSession> {
    const wash = await this.washRepository.findById(washId);
    if (!wash) throw new AppError(404, 'WASH_RECORD_NOT_FOUND', 'Wash not found.');
    if (wash.outletId !== auth.outletId) {
      throw new AppError(403, 'ISOLATION_VIOLATION', 'Wash belongs to another outlet.');
    }

    const assessment = await this.scratch.assessFromImageBuffer(imageBuffer, auth);
    const recommendations = this.treatmentEngine.recommend(assessment);

    const session: TreatmentSession = {
      sessionId: `tsess-${uuidv4()}`,
      washId,
      supervisorId: auth.userId,
      scratchAssessmentJson: assessment as unknown as Record<string, unknown>,
      recommendations,
      recommendationJsonVersion: '1',
      createdAt: createTimestamp(),
    };

    if (!isDatabaseEnabled()) {
      InMemoryDb.treatmentSessions.set(session.sessionId, session);
    } else {
      await withPgClient(async (c) => {
        await c.query(
          `INSERT INTO treatment_sessions (
            session_id, wash_id, supervisor_id, recommendation_json_version,
            scratch_assessment_json, recommendations_json, created_at
          ) VALUES ($1,$2,$3,$4,$5,$6,$7)`,
          [
            session.sessionId,
            session.washId,
            session.supervisorId,
            session.recommendationJsonVersion ?? '1',
            JSON.stringify(session.scratchAssessmentJson),
            JSON.stringify(session.recommendations),
            session.createdAt.toDate(),
          ],
        );
      });
    }

    return session;
  }

  async saveCustomerSignOff(
    washId: string,
    signaturePngBase64: string,
    auth: AuthContext,
  ): Promise<{ storageKey: string; auditHash: string }> {
    const wash = await this.washRepository.findById(washId);
    if (!wash) throw new AppError(404, 'WASH_RECORD_NOT_FOUND', 'Wash not found.');
    if (wash.outletId !== auth.outletId) {
      throw new AppError(403, 'ISOLATION_VIOLATION', 'Wash belongs to another outlet.');
    }

    const buf = Buffer.from(signaturePngBase64.replace(/^data:image\/\w+;base64,/, ''), 'base64');
    const ctx = resolveStorageContext(auth, wash.customerId);
    const storage = getStorageProvider(ctx);
    const file = await storage.uploadFile({
      fileBuffer: buf,
      fileName: `signoff-${washId}.png`,
      mimeType: 'image/png',
      outletId: auth.outletId,
      washId,
      imageCategory: 'damage-evidence',
    });

    const auditHash = crypto.createHash('sha256').update(buf).digest('hex');
    const storageKey = file.fileId;

    if (!isDatabaseEnabled()) {
      const sessions = Array.from(InMemoryDb.treatmentSessions.values()).filter((s) => s.washId === washId);
      const latest = sessions.sort((a, b) => b.createdAt.toMillis() - a.createdAt.toMillis())[0];
      if (latest) {
        latest.customerSignOffStorageKey = storageKey;
        InMemoryDb.treatmentSessions.set(latest.sessionId, latest);
      }
    } else {
      await withPgClient(async (c) => {
        await c.query(
          `UPDATE treatment_sessions SET customer_sign_off_storage_key = $2
           WHERE wash_id = $1 AND session_id = (
             SELECT session_id FROM treatment_sessions WHERE wash_id = $1 ORDER BY created_at DESC LIMIT 1
           )`,
          [washId, storageKey],
        );
      });
    }

    await auditServiceInstance.log({
      tenantId: auth.tenantId,
      organizationId: auth.organizationId,
      outletId: auth.outletId,
      userId: auth.userId,
      actionType: 'TREATMENT_SIGNED_OFF',
      resourceId: washId,
      resourceType: 'WashRecord',
      ipAddress: '0.0.0.0',
      metadata: { auditHash, storageKey },
    });

    return { storageKey, auditHash };
  }
}

export const supervisorServiceInstance = new SupervisorService();
