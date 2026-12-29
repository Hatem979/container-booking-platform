FROM nginx:1.30.9-alpine

COPY app/ /usr/share/nginx/html/

EXPOSE 80