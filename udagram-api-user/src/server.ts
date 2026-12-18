import cors from 'cors';
import express from 'express';
import {sequelize} from './sequelize';

import {IndexRouter} from './controllers/v0/index.router';

import bodyParser from 'body-parser';
import {config} from './config/config';
import {V0_USER_MODELS} from './controllers/v0/model.index';


(async () => {
  await sequelize.addModels(V0_USER_MODELS);

  console.debug("Initialize database connection...");
  await sequelize.sync();

  const app = express();
  const port = process.env.PORT || 8080;

  app.use(bodyParser.json());

  // Log every API call (method, path, status code, duration) to capture
  // user activity in the container logs (visible with "kubectl logs <pod>")
  app.use((req, res, next) => {
    const start = Date.now();
    res.on('finish', () => {
      console.log(
          `${new Date().toISOString()} [backend-user] ` +
          `${req.method} ${req.originalUrl} -> ${res.statusCode} ` +
          `(${Date.now() - start}ms)`,
      );
    });
    next();
  });

  // We set the CORS origin to * so that we don't need to
  // worry about the complexities of CORS this lesson. It's
  // something that will be covered in the next course.
  app.use(cors({
    allowedHeaders: [
      'Origin', 'X-Requested-With',
      'Content-Type', 'Accept',
      'X-Access-Token', 'Authorization',
    ],
    methods: 'GET,HEAD,OPTIONS,PUT,PATCH,POST,DELETE',
    preflightContinue: true,
    origin: '*',
  }));

  app.use('/api/v0/', IndexRouter);

  // Root URI call
  app.get( '/', async ( req, res ) => {
    res.send( '/api/v0/' );
  } );


  // Start the Server
  app.listen( port, () => {
    console.log( `backend-user service running on port ${port} (${config.url})` );
    console.log( `press CTRL+C to stop server` );
  } );
})();
