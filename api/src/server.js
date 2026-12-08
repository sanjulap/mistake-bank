const config = require('./config/env');
const { connectDb } = require('./config/db');
const app = require('./app');

async function start() {
  try {
    await connectDb(config.mongoUri);
    app.listen(config.port, () => {
      console.log(`Mistake Bank API listening on http://localhost:${config.port}`);
    });
  } catch (err) {
    console.error('Failed to start server:', err.message);
    process.exit(1);
  }
}

start();
