FROM nginx:alpine

# Remove default config
RUN rm /etc/nginx/conf.d/default.conf

# Copy nginx config for static serving
COPY nginx.conf /etc/nginx/nginx.conf

# Copy the static frontend
COPY html/ /usr/share/nginx/html

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
