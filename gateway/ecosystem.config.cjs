// PM2 (CommonJS explícito con .cjs porque package.json usa "type": "module").
// Los secretos no van aquí: vienen de .env, cargado por dotenv en src/server.js.
module.exports = {
  apps: [
    {
      name: 'soat-gateway',
      script: 'src/server.js',
      cwd: __dirname,
      env: { NODE_ENV: 'production' },
    },
  ],
};
