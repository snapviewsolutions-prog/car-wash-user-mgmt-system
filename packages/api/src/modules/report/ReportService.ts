import { WashRecord, PaginatedResponse } from '@carwash/shared';
import { InMemoryDb } from '../../repositories/InMemoryDb';
import { formatPaginatedResponse } from '../../shared/utils';

export interface RevenueSummary {
  outletId: string;
  totalRevenue: number;
  completedWashCount: number;
  revenueByServiceType: Record<string, number>;
  revenueByPaymentMethod: Record<string, number>;
  startDate: Date;
  endDate: Date;
}

export class ReportService {
  async getRevenueSummary(outletId: string, startDate: Date, endDate: Date): Promise<RevenueSummary> {
    const startMs = startDate.getTime();
    const end = new Date(endDate);
    end.setHours(23, 59, 59, 999);
    const endMs = end.getTime();

    const completedWashes = Array.from(InMemoryDb.washes.values()).filter(
      (w) =>
        w.outletId === outletId &&
        w.status === 'Completed' &&
        w.endTime &&
        w.endTime.toMillis() >= startMs &&
        w.endTime.toMillis() <= endMs,
    );

    let totalRevenue = 0;
    const revenueByServiceType: Record<string, number> = {};
    const revenueByPaymentMethod: Record<string, number> = {};

    for (const wash of completedWashes) {
      const amount = wash.amountPaid || 0;
      totalRevenue += amount;

      revenueByServiceType[wash.serviceType] =
        (revenueByServiceType[wash.serviceType] || 0) + amount;

      const pm = wash.paymentMethod || 'UNKNOWN';
      revenueByPaymentMethod[pm] = (revenueByPaymentMethod[pm] || 0) + amount;
    }

    return {
      outletId,
      totalRevenue,
      completedWashCount: completedWashes.length,
      revenueByServiceType,
      revenueByPaymentMethod,
      startDate,
      endDate: end,
    };
  }

  async listCompletedTransactions(
    outletId: string,
    startDate: Date,
    endDate: Date,
    page: number,
    pageSize: number,
  ): Promise<PaginatedResponse<WashRecord>> {
    const startMs = startDate.getTime();
    const end = new Date(endDate);
    end.setHours(23, 59, 59, 999);
    const endMs = end.getTime();

    const list = Array.from(InMemoryDb.washes.values()).filter(
      (w) =>
        w.outletId === outletId &&
        w.status === 'Completed' &&
        w.endTime &&
        w.endTime.toMillis() >= startMs &&
        w.endTime.toMillis() <= endMs,
    );

    list.sort((a, b) => (b.endTime?.toMillis() || 0) - (a.endTime?.toMillis() || 0));

    const totalCount = list.length;
    const p = Math.max(1, page);
    const ps = Math.min(Math.max(1, pageSize), 200);
    const startIndex = (p - 1) * ps;
    const slice = list.slice(startIndex, startIndex + ps);

    return formatPaginatedResponse(slice, p, ps, totalCount);
  }

  async exportPdf(
    outletId: string,
    startDate: Date,
    endDate: Date,
  ): Promise<{ pdfBuffer: Buffer; fileName: string }> {
    const summary = await this.getRevenueSummary(outletId, startDate, endDate);

    const pdfContentString = JSON.stringify({
      title: 'Outlet Revenue Report',
      outletId: summary.outletId,
      totalRevenue: summary.totalRevenue,
      completedWashCount: summary.completedWashCount,
      serviceBreakdown: summary.revenueByServiceType,
      paymentBreakdown: summary.revenueByPaymentMethod,
      range: `${summary.startDate.toISOString()} to ${summary.endDate.toISOString()}`,
    });

    const pdfBuffer = Buffer.from(pdfContentString, 'utf-8');
    const fileName = `Report-${outletId}-${Date.now()}.pdf`;

    return { pdfBuffer, fileName };
  }
}
export const reportServiceInstance = new ReportService();
