FROM node:22-alpine
WORKDIR /app
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx
COPY --chown=node:node package.json server.js ./
USER node
EXPOSE 8080
CMD ["node", "server.js"]
