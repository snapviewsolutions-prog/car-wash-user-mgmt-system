/**
 * @deprecated AI jobs run in-process inside the API (`packages/api`).
 * Start the API with `npm run api:dev` — no separate worker or Redis required.
 */
console.log(
  '[ai-service] Deprecated: AI jobs run in-process with the API. Use: npm run api:dev',
);
process.exit(0);
