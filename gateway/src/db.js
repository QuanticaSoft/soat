import pg from 'pg';

const { Pool } = pg;

// DB "soat" dedicada con su propio rol: no comparte tablas ni credenciales
// con otros servicios que usan el mismo Postgres.
export const pool = new Pool({
  host: process.env.PGHOST || '127.0.0.1',
  port: Number(process.env.PGPORT || 5432),
  database: process.env.PGDATABASE || 'soat',
  user: process.env.PGUSER || 'soat_gateway',
  password: process.env.PGPASSWORD,
});
