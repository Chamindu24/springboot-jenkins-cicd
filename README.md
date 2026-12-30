# Spring Boot Jenkins CI/CD Pipeline

A Spring Boot application packaged with Maven and delivered through Jenkins, Docker, SonarQube, and Kubernetes.

The application provides a dashboard page and health endpoint:

- `/` - CI/CD pipeline dashboard
- `/health` - application health check

## Architecture

```text
Developer -> GitHub -> Jenkins -> Maven -> Tests
                               |
                               +-> SonarQube
                               |
                               +-> Docker Hub
                                        |
                                        v
                              Kubernetes Deployment
                              (2 application replicas)
                                        |
                                        v
                              Kubernetes NodePort Service
```

## Technology Stack

- Java 17 project configuration
- Spring Boot 4.2.1
- Maven Wrapper
- JUnit 5 and Spring MockMvc
- Jenkins Pipeline
- SonarQube
- Docker and Docker Hub
- Kubernetes

## Repository Structure

```text
.
├── JenkinsFile
├── Dockerfile
├── pom.xml
├── mvnw
├── src/
│   ├── main/
│   │   ├── java/
│   │   └── resources/
│   │       └── static/index.html
│   └── test/
│       └── java/
└── spring-boot-app-manifests/
    ├── deployment.yml
    └── service.yml
```

## Run Locally

### Prerequisites

- Java 17 or newer
- Docker, if running through a container

No local Maven installation is required because the project includes the Maven Wrapper.

### Run with Maven

```bash
./mvnw spring-boot:run
```

Open:

- http://localhost:8080
- http://localhost:8080/health

### Run Tests

```bash
./mvnw test
```

### Package the Application

```bash
./mvnw clean package
```

The executable JAR is created at:

```text
target/demo-0.0.1-SNAPSHOT.jar
```

### Run with Docker

Build the JAR before building the Docker image:

```bash
./mvnw clean package
docker build -t springboot-jenkins-cicd:local .
docker run --rm -p 8080:8080 springboot-jenkins-cicd:local
```

## Jenkins Pipeline

The Jenkins pipeline is defined in `JenkinsFile`. It runs in a Docker agent and uses Docker-outside-of-Docker to build images.

The pipeline stages are:

1. **Checkout** - marks the Jenkins workspace and verifies the repository.
2. **Test** - runs `./mvnw test`.
3. **Build** - packages the application with `./mvnw clean package`.
4. **Static Code Analysis** - sends the project to SonarQube.
5. **Build and Push Docker Image** - builds and pushes a build-numbered image to Docker Hub.
6. **Update Deployment File** - replaces the image tag in the Kubernetes manifest and pushes the change to GitHub.

### Jenkins Agent Configuration

The pipeline expects a Docker-based Jenkins agent capable of running Maven and Docker:

```groovy
image 'chamindu24/jenkins-maven-docker-agent:v1'
args '--user root -v /var/run/docker.sock:/var/run/docker.sock'
```

### Jenkins Credentials

Create the following Jenkins credentials:

| Credential ID | Type | Purpose |
| --- | --- | --- |
| `sonarqube` | Secret text | SonarQube authentication token |
| `docker-cred` | Username with password | Docker Hub authentication |
| `github` | Secret text | GitHub personal access token |

The Jenkins pipeline also uses the Jenkins build number in the Docker image tag:

```text
chamindu24/ultimate-cicd:<BUILD_NUMBER>
```

### SonarQube Configuration

Set SonarQube host URL and credentials in Jenkins. The pipeline expects a SonarQube server and the `sonarqube` secret credential.

## Kubernetes Deployment

The Kubernetes resources are stored in `spring-boot-app-manifests/`.

Before applying the deployment, replace `replaceImageTag` with a published image tag:

```bash
sed -i "s/replaceImageTag/1/g" spring-boot-app-manifests/deployment.yml
kubectl apply -f spring-boot-app-manifests/deployment.yml
kubectl apply -f spring-boot-app-manifests/service.yml
```

The deployment creates two replicas and the service exposes the application using a Kubernetes `NodePort`.

Check the resources:

```bash
kubectl get deployments,pods,services
kubectl rollout status deployment/spring-boot-app
```

Find the assigned NodePort and open the application:

```bash
kubectl get service spring-boot-app-service
```

The application listens on container port `8080`; the service maps it to port `80`.
