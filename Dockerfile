# 构建阶段
FROM node:lts AS build 
WORKDIR /app
COPY . .
RUN npm install && \
  npm run build

# 运行阶段
FROM node:lts AS runtime 
WORKDIR /app
COPY --from=build /app/dist /app
RUN npm install -g http-server

EXPOSE 7789

CMD ["http-server", "/app", "-p", "7789"]