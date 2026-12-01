/** Bearer-token clients do not need browser cookie credentials. */
export function corsOptions(value: string) {
  const origins = value.split(',').map(origin => origin.trim()).filter(Boolean);
  return {
    origin: origins.includes('*') ? '*' : origins.length === 0 ? false : origins,
    credentials: !origins.includes('*'),
  };
}
