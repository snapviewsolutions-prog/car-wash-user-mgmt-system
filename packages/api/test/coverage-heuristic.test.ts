import { CoverageHeuristicService } from '../src/modules/coverage/CoverageHeuristicService';

describe('CoverageHeuristicService (P9.3)', () => {
  const svc = new CoverageHeuristicService();

  it('passes for adequate resolution and non-flat buffer', () => {
    const buf = Buffer.alloc(2048, 0);
    for (let i = 0; i < buf.length; i++) buf[i] = (i * 17) % 256;
    const r = svc.assess(buf, { width: 1280, height: 720 });
    expect(r.passed).toBe(true);
  });

  it('flags overlap when multiple prior captures within 5s', () => {
    const buf = Buffer.alloc(512, 1);
    const now = Date.now();
    const r = svc.assess(buf, {
      width: 1280,
      height: 720,
      priorCaptureMs: [now - 2000, now - 1000],
    });
    expect(r.passed).toBe(false);
    expect(r.overlapWarning).toContain('5s');
  });
});
