const app = require('./src/app');
const environment = require('./src/config/environment');
const initDatabase = require('./src/config/init-database');
const http = require('http');
const { attachMessagingSocket } = require('./src/modules/messaging/messaging.socket');
const messagingController = require('./src/modules/messaging/messaging.controller');
const { installDev4Integrations } = require('./src/modules/dev4-integrations');

initDatabase()
  .then(() => {
    const server = http.createServer(app);
    const messagingIo = attachMessagingSocket(server);
    messagingController.setMessagingSocket(messagingIo);
    installDev4Integrations(messagingIo);
    server.listen(environment.port, () => {
      console.log(`SmartCar API listening on port ${environment.port}`);
    });
  })
  .catch((error) => {
    console.error('Failed to initialize MySQL database:', error);
    process.exit(1);
  });
