# Use Java 21 runtime
FROM eclipse-temurin:21-jre

# Set working directory
WORKDIR /opt/app

# Copy the Spring Boot JAR
COPY target/demo-0.0.1-SNAPSHOT.jar app.jar

# Start the application
ENTRYPOINT ["java", "-jar", "app.jar"]