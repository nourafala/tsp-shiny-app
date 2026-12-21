pipeline {
    agent any

    environment {
        IMAGE_NAME = 'tsp-shiny-app:v1'
        DEPLOYMENT_NAME = 'tsp-shiny-app'
    }

    stages {
        stage('Checkout Git') {
            steps {
                checkout scm
            }
        }

        stage('Build Docker Image') {
            steps {
                sh 'docker build -t ${IMAGE_NAME} .'
            }
        }

        stage('Deploy to Kubernetes') {
            steps {
                sh 'kubectl apply -f k8s/'
                sh 'kubectl rollout restart deployment/${DEPLOYMENT_NAME}'
                sh 'kubectl rollout status deployment/${DEPLOYMENT_NAME} --timeout=180s'
            }
        }
    }

    post {
        always {
            sh 'docker image inspect ${IMAGE_NAME} >/dev/null 2>&1 || true'
        }
    }
}
