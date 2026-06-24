import { validateEnv } from '../src/config/env';

describe('validateEnv AWS S3 conditional (non-test NODE_ENV)', () => {
  let exitSpy: jest.SpyInstance;

  const keys = [
    'JWT_SECRET',
    'JWT_REFRESH_SECRET',
    'AWS_REGION',
    'AWS_S3_BUCKET',
    'NODE_ENV',
  ] as const;

  const saved: Partial<Record<(typeof keys)[number], string | undefined>> = {};

  beforeEach(() => {
    for (const k of keys) {
      saved[k] = process.env[k];
      delete process.env[k];
    }
    exitSpy = jest.spyOn(process, 'exit').mockImplementation(() => {
      throw new Error('process.exit(1)');
    });
    jest.spyOn(console, 'error').mockImplementation(() => {});
  });

  afterEach(() => {
    for (const k of keys) {
      if (saved[k] === undefined) delete process.env[k];
      else process.env[k] = saved[k];
    }
    exitSpy.mockRestore();
    jest.restoreAllMocks();
  });

  const baseAws = (): Record<string, string> => ({
    NODE_ENV: 'staging',
    JWT_SECRET: 'x'.repeat(32),
    JWT_REFRESH_SECRET: 'y'.repeat(32),
    AWS_REGION: 'ap-south-1',
    AWS_S3_BUCKET: 'snapview-carwash-uploads',
  });

  it('requires AWS_REGION and AWS_S3_BUCKET outside test', () => {
    const { AWS_REGION: _r, AWS_S3_BUCKET: _b, ...withoutAws } = baseAws();
    void _r;
    void _b;
    Object.assign(process.env, withoutAws);

    expect(() => validateEnv()).toThrow(/process.exit/);
    expect(exitSpy).toHaveBeenCalledWith(1);
  });

  it('passes when AWS vars present and NODE_ENV is not test', () => {
    Object.assign(process.env, baseAws());
    let cfg!: ReturnType<typeof validateEnv>;
    expect(() => {
      cfg = validateEnv();
    }).not.toThrow();
    expect(cfg.AWS_REGION).toBe('ap-south-1');
    expect(cfg.NODE_ENV).toBe('staging');
  });
});
