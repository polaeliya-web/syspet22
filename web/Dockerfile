FROM nginxinc/nginx-unprivileged:1.27-alpine
USER root
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY index.html style.css app.js creature.js /usr/share/nginx/html/
# the shared data volume is mounted here; uid 1000 (the collector) owns it
RUN mkdir -p /usr/share/nginx/html/data && chown 1000:1000 /usr/share/nginx/html/data
USER 101
