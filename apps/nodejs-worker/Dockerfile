FROM node:20-alpine

WORKDIR /usr/src/app
COPY package.json package-lock.json* ./
RUN npm install --omit=dev || npm install
COPY . .

USER node
CMD ["npm", "start"]
