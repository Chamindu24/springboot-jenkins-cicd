# Spring Boot CI/CD with Jenkins, SonarQube and Argo CD

A Spring Boot application with a CI pipeline in Jenkins and GitOps delivery to Kubernetes through Argo CD.

![Architecture diagram](screenshots/archi-diagram.png)

## Contents

- [How it works](#how-it-works)
- [Tech stack](#tech-stack)
- [Project structure](#project-structure)
- [Run locally](#run-locally)
- [AWS EC2 server](#aws-ec2-server)
- [Install Jenkins](#install-jenkins)
- [Install SonarQube](#install-sonarqube)
- [Install Docker](#install-docker)
- [Configure the pipeline](#configure-the-pipeline)
- [Deploy with Argo CD](#deploy-with-argo-cd)
- [Security notes](#security-notes)

## How it works

1. A Jenkins job checks out the code from GitHub.
2. Maven tests and packages the application.
3. SonarQube analyzes the code.
4. Jenkins builds a Docker image and pushes it to Docker Hub, tagged with the build number.
5. Jenkins commits the new tag to the Kubernetes deployment manifest.
6. Argo CD syncs the manifests to the cluster.

The application serves a dashboard at `/` and a health check at `/health`.

## Tech stack

| Area | Tools |
|---|---|
| Application | Spring Boot 4.2.1, Maven Wrapper (Java 17 target) |
| Testing | JUnit 5, MockMvc |
| CI | Jenkins (declarative pipeline, Docker agent) |
| Code analysis | SonarQube |
| Containers | Docker, Docker Hub (Java 21 runtime) |
| CD | Argo CD (installed with the Argo CD Operator) |
| Platform | Kubernetes (Minikube), AWS EC2 |

## Project structure

```text
springboot-jenkins-cicd/
├── Argo_CD/argocd-basic.yaml
├── spring-boot-app-manifests/   # deployment.yml, service.yml
├── src/main/                    # application code and dashboard page
├── src/test/                    # tests
├── screenshots/
├── Dockerfile                   # application image
├── JenkinsAgent.Dockerfile      # Maven + Docker CLI + Git agent
├── JenkinsFile
├── mvnw
└── pom.xml
```

## Run locally

You need Java 17 or newer. Maven is provided by the wrapper.

```bash
git clone https://github.com/Chamindu24/springboot-jenkins-cicd.git
cd springboot-jenkins-cicd
./mvnw test
./mvnw spring-boot:run
```

Open `http://localhost:8080` and `http://localhost:8080/health`.

To run it in Docker, package the JAR first:

```bash
./mvnw clean package
docker build -t ultimate-cicd-pipeline:v1 .
docker run -d -p 8010:8080 ultimate-cicd-pipeline:v1
```

Then open `http://localhost:8010`.

## AWS EC2 server

Jenkins, SonarQube and Docker run on an Ubuntu EC2 instance.

```bash
chmod 400 <your-key>.pem
ssh -i <your-key>.pem ubuntu@<ec2-public-ip>
free -h && nproc && df -h
```

Security group ports, open to your own IP only:

| Port | Use |
|---|---|
| 22 | SSH |
| 8080 | Jenkins |
| 9000 | SonarQube |

![EC2 instance](screenshots/ec2-aws.png)
![Security group rules](screenshots/securitygroups-aws.png)

## Install Jenkins

```bash
sudo apt update
sudo apt install fontconfig openjdk-21-jre -y

sudo mkdir -p /usr/share/keyrings
sudo wget -O /usr/share/keyrings/jenkins-keyring.asc \
  https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/usr/share/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
  | sudo tee /etc/apt/sources.list.d/jenkins.list > /dev/null

sudo apt update
sudo apt install jenkins -y
sudo systemctl enable --now jenkins
sudo systemctl status jenkins
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```

Open `http://<ec2-public-ip>:8080`, unlock Jenkins, and install the **Docker Pipeline** and **SonarQube Scanner** plugins.

## Install SonarQube

SonarQube runs as its own user. This setup uses Java 21.

```bash
sudo apt install unzip wget openjdk-21-jre -y
sudo adduser sonarqube

cd /tmp
wget -O sonarqube.zip https://binaries.sonarsource.com/Distribution/sonarqube/sonarqube-26.12.0.136340.zip
sudo unzip sonarqube.zip -d /opt
sudo mv /opt/sonarqube-26.12.0.136340 /opt/sonarqube
sudo chown -R sonarqube:sonarqube /opt/sonarqube

sudo -u sonarqube /opt/sonarqube/bin/linux-x86-64/sonar.sh start
sudo -u sonarqube /opt/sonarqube/bin/linux-x86-64/sonar.sh status
```

Open `http://<ec2-public-ip>:9000`, change the default password, and generate a token under **My Account → Security**.

![SonarQube analysis](screenshots/sonarqube.png)

## Install Docker

```bash
sudo apt update
sudo apt install docker.io -y
sudo usermod -aG docker jenkins
sudo usermod -aG docker ubuntu
sudo systemctl restart docker
sudo systemctl restart jenkins
```

Log out and back in so the group change applies to your user.

## Configure the pipeline

### Credentials

Add these under **Manage Jenkins → Credentials**:

| ID | Type | Purpose |
|---|---|---|
| `sonarqube` | Secret text | SonarQube token |
| `docker-cred` | Username with password | Docker Hub login |
| `github` | Secret text | GitHub personal access token |

### Job

Create a **Pipeline** job using **Pipeline script from SCM**, with the repository URL, branch `main`, and script path `JenkinsFile`.

Set `SONAR_URL` in `JenkinsFile` to your SonarQube address. The final stage also needs `GIT_USER_NAME` and `GIT_REPO_NAME`; add them at the top of the `pipeline` block or as Jenkins global variables:

```groovy
environment {
  GIT_USER_NAME = 'Chamindu24'
  GIT_REPO_NAME = 'springboot-jenkins-cicd'
}
```

### Stages

| Stage | What it does |
|---|---|
| Checkout | Marks the workspace as safe for Git and checks its status |
| Test | `./mvnw test` |
| Build | `./mvnw clean package` |
| Static Code Analysis | Sends results to SonarQube |
| Build and Push Docker Image | Pushes `chamindu24/ultimate-cicd:<BUILD_NUMBER>` |
| Update Deployment File | Commits the new tag to `deployment.yml` |

The agent image, `chamindu24/jenkins-maven-docker-agent:v1`, is built from `JenkinsAgent.Dockerfile`. It uses the host's Docker daemon through the mounted socket.

![Jenkins pipeline](screenshots/jenkins.png)

## Deploy with Argo CD

Run these on a machine with Minikube and `kubectl`:

```bash
minikube start --memory=4098 --driver=docker

kubectl create -f https://github.com/operator-framework/operator-lifecycle-manager/releases/download/v0.25.0/crds.yaml
kubectl create -f https://github.com/operator-framework/operator-lifecycle-manager/releases/download/v0.25.0/olm.yaml
kubectl create -f https://operatorhub.io/install/argocd-operator.yaml
kubectl get pods -n operators

kubectl apply -f Argo_CD/argocd-basic.yaml
minikube service example-argocd-server
```

Sign in as `admin`:

```bash
kubectl get secret example-argocd-cluster -o jsonpath="{.data.admin\.password}" | base64 -d
```

Create an application with these settings:

| Setting | Value |
|---|---|
| Repository | `https://github.com/Chamindu24/springboot-jenkins-cicd.git` |
| Path | `spring-boot-app-manifests` |
| Cluster | `https://kubernetes.default.svc` |
| Namespace | `default` |
| Sync policy | Automatic |

Then verify the deployment (two replicas behind a NodePort Service):

```bash
kubectl get deployments,pods,services
kubectl rollout status deployment/spring-boot-app
minikube service spring-boot-app-service --url
```

![Argo CD application](screenshots/argocd.png)

## Security notes

This is a learning setup. Before using it for anything real:

- Restrict EC2 ports and put Jenkins and SonarQube behind HTTPS.
- Treat access to the Docker socket as root access to the host.
- Keep passwords and tokens out of the repository.
- Stop or terminate the EC2 instance when you are not using it.

## Author

**Chamindu Sathsara** – [@Chamindu24](https://github.com/Chamindu24)