FROM node:22-bookworm-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl procps \
 && rm -rf /var/lib/apt/lists/* /usr/share/doc /usr/share/man \
           /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx

WORKDIR /app
COPY nodejs/index.js /app/index.js
COPY entrypoint.sh /entrypoint.sh
RUN chmod -R 777 /app && chmod +x /entrypoint.sh

ENV PORT=3000
ENV FILE_PATH=/app/.npm
EXPOSE 3000

CMD ["/entrypoint.sh"]