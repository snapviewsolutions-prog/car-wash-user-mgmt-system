/** Supervisor onboarding state machine (P6.1): IDLE→PLATES→360_CAP→… */
export type SupervisorStep =
  | 'IDLE'
  | 'PLATES_FRONT'
  | 'PLATES_BACK'
  | 'BIND_VEHICLE'
  | 'SEGMENTS'
  | 'SCRATCH'
  | 'TREATMENT'
  | 'SIGN_OFF'
  | 'DONE';

export const SUPERVISOR_STEP_LABELS: Record<SupervisorStep, string> = {
  IDLE: 'Start',
  PLATES_FRONT: 'Front plate',
  PLATES_BACK: 'Rear plate',
  BIND_VEHICLE: 'Bind vehicle',
  SEGMENTS: 'Six segments',
  SCRATCH: 'Scratch scan',
  TREATMENT: 'Recommendations',
  SIGN_OFF: 'Customer sign-off',
  DONE: 'Complete',
};

export function nextStep(step: SupervisorStep): SupervisorStep {
  const order: SupervisorStep[] = [
    'IDLE',
    'PLATES_FRONT',
    'PLATES_BACK',
    'BIND_VEHICLE',
    'SEGMENTS',
    'SCRATCH',
    'TREATMENT',
    'SIGN_OFF',
    'DONE',
  ];
  const i = order.indexOf(step);
  return order[Math.min(i + 1, order.length - 1)];
}
