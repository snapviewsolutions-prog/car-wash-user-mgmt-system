/**
 * Property-based test: Env Validation
 *
 * Feature: car-wash-management-platform
 * Property 0: Env Validation
 *
 * **Validates: Requirements 4.4**
 *
 * Property: Any startup with a missing required env var must exit before
 * accepting connections.
 *
 * We verify this by checking that validateEnv() calls process.exit(1)
 * whenever any subset of the required environment variables is absent.
 */

import * as fc from 'fast-check';
import { REQUIRED_ENV_VARS, validateEnv } from '../../src/config/env';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/** Build a process.env snapshot with exactly the given keys set to a value. */
function buildEnv(presentKeys: readonly string[]): Record<string, string> {
  const env: Record<string, string> = {};
  for (const key of presentKeys) {
    env[key] = `test-value-for-${key}`;
  }
  return env;
}

/** Replace process.env for the duration of a callback, then restore it. */
function withEnv<T>(overrides: Record<string, string | undefined>, fn: () => T): T {
  const saved: Record<string, string | undefined> = {};

  // Save and clear all required vars first so we start from a clean slate
  for (const key of REQUIRED_ENV_VARS) {
    saved[key] = process.env[key];
    delete process.env[key];
  }

  // Apply the overrides
  for (const [key, value] of Object.entries(overrides)) {
    if (value === undefined) {
      delete process.env[key];
    } else {
      process.env[key] = value;
    }
  }

  try {
    return fn();
  } finally {
    // Restore original values
    for (const key of REQUIRED_ENV_VARS) {
      if (saved[key] === undefined) {
        delete process.env[key];
      } else {
        process.env[key] = saved[key];
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Arbitraries
// ---------------------------------------------------------------------------

/**
 * Generates a strict subset of REQUIRED_ENV_VARS that is missing at least
 * one variable (i.e. the subset has fewer elements than the full set).
 */
const arbMissingSubset = fc
  .subarray(Array.from(REQUIRED_ENV_VARS), {
    minLength: 0,
    maxLength: REQUIRED_ENV_VARS.length - 1,
  })
  .filter((subset) => subset.length < REQUIRED_ENV_VARS.length);

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

describe('Property 0: Env Validation — missing required env var causes exit', () => {
  let exitSpy: jest.SpyInstance;
  let consoleErrorSpy: jest.SpyInstance;

  beforeEach(() => {
    // Mock process.exit so it throws instead of terminating the test process.
    exitSpy = jest
      .spyOn(process, 'exit')
      .mockImplementation((code?: string | number | null | undefined) => {
        throw new Error(`process.exit called with code ${code}`);
      });

    // Suppress console.error output during tests to keep output clean.
    consoleErrorSpy = jest.spyOn(console, 'error').mockImplementation(() => {});
  });

  afterEach(() => {
    exitSpy.mockRestore();
    consoleErrorSpy.mockRestore();
  });

  /**
   * Core property: for any subset of required env vars that is missing at
   * least one variable, validateEnv() must call process.exit(1).
   */
  it('calls process.exit(1) for any subset missing at least one required var', () => {
    fc.assert(
      fc.property(arbMissingSubset, (presentKeys) => {
        const env = buildEnv(presentKeys);

        let exitCalled = false;
        withEnv(env, () => {
          try {
            validateEnv();
          } catch (err) {
            // process.exit mock throws — check it was our mock
            if (err instanceof Error && err.message.startsWith('process.exit called')) {
              exitCalled = true;
            } else {
              throw err;
            }
          }
        });

        return exitCalled;
      }),
      { numRuns: 100, verbose: true },
    );
  });

  /**
   * Complementary property: when ALL required env vars are present,
   * validateEnv() must NOT call process.exit and must return a config object
   * containing all required keys.
   */
  it('does NOT call process.exit when all required vars are present', () => {
    const fullEnv = buildEnv(REQUIRED_ENV_VARS);

    let config: ReturnType<typeof validateEnv> | undefined;
    withEnv(fullEnv, () => {
      config = validateEnv();
    });

    expect(exitSpy).not.toHaveBeenCalled();
    expect(config).toBeDefined();

    // Every required var must be present in the returned config
    for (const key of REQUIRED_ENV_VARS) {
      expect((config as unknown as Record<string, unknown>)[key]).toBeTruthy();
    }
  });

  /**
   * Boundary property: when exactly one required var is missing,
   * process.exit(1) must still be called.
   */
  it('calls process.exit(1) when exactly one required var is missing', () => {
    fc.assert(
      fc.property(
        fc.integer({ min: 0, max: REQUIRED_ENV_VARS.length - 1 }),
        (missingIndex) => {
          const presentKeys = REQUIRED_ENV_VARS.filter((_, i) => i !== missingIndex);
          const env = buildEnv(presentKeys);

          let exitCalled = false;
          withEnv(env, () => {
            try {
              validateEnv();
            } catch (err) {
              if (err instanceof Error && err.message.startsWith('process.exit called')) {
                exitCalled = true;
              } else {
                throw err;
              }
            }
          });

          return exitCalled;
        },
      ),
      { numRuns: 100, verbose: true },
    );
  });

  /**
   * Error message property: the console.error message must name the missing
   * variable(s) so operators can diagnose startup failures quickly.
   */
  it('logs the name of each missing variable in the error message', () => {
    fc.assert(
      fc.property(arbMissingSubset, (presentKeys) => {
        const presentSet = new Set(presentKeys);
        const missingKeys = REQUIRED_ENV_VARS.filter((k) => !presentSet.has(k));
        const env = buildEnv(presentKeys);

        withEnv(env, () => {
          try {
            validateEnv();
          } catch {
            // swallow the mock exit throw
          }
        });

        // Verify each missing key appears in at least one console.error call
        const allErrorMessages = consoleErrorSpy.mock.calls
          .flat()
          .map((arg) => String(arg))
          .join(' ');

        return missingKeys.every((key) => allErrorMessages.includes(key));
      }),
      { numRuns: 100, verbose: true },
    );
  });
});
