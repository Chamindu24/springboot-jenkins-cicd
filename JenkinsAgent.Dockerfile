
# Use Maven with JDK 21
FROM maven:3.9.9-eclipse-temurin-21

# Run installation commands as root
USER root

# Install Docker CLI and Git
RUN apt-get update \
    && apt-get install -y --no-install-recommends docker.io git \
    && rm -rf /var/lib/apt/lists/*

# Set working directory
WORKDIR /workspace
