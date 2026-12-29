FROM node:24-alpine
WORKDIR /site
ENV NEXT_TELEMETRY_DISABLED=1
COPY --chown=node:node package*.json .
RUN npm ci
COPY --chown=node:node . .
RUN npm run build
USER node
CMD ["npm","start"]
