# Stage 1: Artifact
FROM scratch AS build

WORKDIR /build

COPY target/spring-petclinic-4.0.0-SNAPSHOT.jar app.jar

# Stage 2: Production
FROM eclipse-temurin:17-jre-alpine AS production

WORKDIR /app

COPY --from=build /build/app.jar app.jar

EXPOSE 8080

ENTRYPOINT ["java", "-jar", "app.jar"]
