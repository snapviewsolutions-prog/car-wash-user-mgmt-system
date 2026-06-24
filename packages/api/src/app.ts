/**
 * Express application factory.
 *
 * Separating app creation from server startup allows the app to be imported
 * in tests without binding to a port.
 */

import express, { Application } from 'express';
import cors from 'cors';
import { requestIdMiddleware } from './middleware/requestId';
import { requestLoggingMiddleware } from './middleware/requestLogging';
import { errorHandler } from './middleware/errorHandler';
import { AuthRouter } from './modules/auth/AuthController';
import { WashRouter } from './modules/wash/WashController';
import { ImageRouter } from './modules/image/ImageController';
import { CustomerRouter } from './modules/customer/CustomerController';
import { PricingRouter } from './modules/pricing/PricingController';
import { ReportRouter } from './modules/report/ReportController';
import { AuditRouter } from './modules/audit/AuditController';
import { PlateRouter } from './modules/plate/PlateController';
import { TenancyRouter } from './modules/tenancy/TenancyController';
import { VehicleProfileRouter } from './modules/vehicle-profile/VehicleProfileController';
import { SupervisorRouter } from './modules/supervisor/SupervisorController';
import { SegmentRouter } from './modules/segment/SegmentController';
import { NotificationRouter } from './modules/notification/NotificationController';
import { MessagingRouter } from './modules/messaging/MessagingController';
import { RetentionRouter } from './modules/retention/RetentionController';
import { DiscoveryRouter } from './modules/discovery/DiscoveryController';
import { TenantRouter } from './modules/tenant/TenantController';

/**
 * Creates and configures the Express application.
 *
 * Middleware and routers are registered here. The server (server.ts) calls
 * this factory after environment validation succeeds.
 */
export function createApp(): Application {
  const app = express();

  app.use(cors());

  // 1. Parse JSON and urlencoded request bodies
  app.use(express.json({ limit: '10mb' })); // Support base64 image transfers
  app.use(express.urlencoded({ extended: true, limit: '10mb' }));

  // 2. Global Request correlation ID (Requirement 16.5)
  app.use(requestIdMiddleware);
  app.use(requestLoggingMiddleware);

  // 3. Health check — public, no auth required (Requirement 18.5)
  app.get('/api/v1/health', (_req, res) => {
    res.status(200).json({ status: 'ok', timestamp: new Date().toISOString() });
  });

  app.use('/api/v1/discovery', DiscoveryRouter);

  // 4. API Domain Routes
  app.use('/api/v1/auth', AuthRouter);
  app.use('/api/v1/washes', WashRouter);
  app.use('/api/v1/tenant', TenantRouter);
  app.use('/api/v1/images', ImageRouter);
  app.use('/api/v1/customers', CustomerRouter);
  app.use('/api/v1/pricing', PricingRouter);
  app.use('/api/v1/reports', ReportRouter);
  app.use('/api/v1/audit', AuditRouter);
  app.use('/api/v1/plates', PlateRouter);
  app.use('/api/v1/tenancy', TenancyRouter);
  app.use('/api/v1/customers', VehicleProfileRouter);
  app.use('/api/v1', SupervisorRouter);
  app.use('/api/v1', SegmentRouter);
  app.use('/api/v1/notifications', NotificationRouter);
  app.use('/api/v1/messaging', MessagingRouter);
  app.use('/api/v1/retention', RetentionRouter);

  // 5. Global Error Handling Middleware (Requirement 16.4)
  app.use(errorHandler);

  return app;
}
