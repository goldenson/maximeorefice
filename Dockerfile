# syntax = docker/dockerfile:1
FROM nginx

COPY ./config/nginx.conf /etc/nginx/conf.d/default.conf
COPY ./_site /usr/share/nginx/html

EXPOSE 80
