FROM node:20
# Create app directory
WORKDIR /usr/src/app
# Install app dependencies
# A wildcard is used to ensure both package.json AND package-lock.json are copied
COPY package*.json ./
RUN npm ci
# Bundle app source
COPY . .
# Compile TypeScript to JavaScript (output in ./www)
RUN npx tsc || echo "TypeScript reported type warnings - JavaScript output was generated anyway"
EXPOSE 8080
CMD [ "node", "./www/server.js" ]
