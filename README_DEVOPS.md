# TSP Shiny - DevOps

## Application en ligne

https://tsp-shiny-app-production.up.railway.app

## Application locale

Construire et lancer avec Docker :

```bash
docker build -t tsp-shiny-app:v1 .
docker run --rm --name tsp-shiny-test -p 3838:3838 tsp-shiny-app:v1
```

Ouvrir ensuite : http://localhost:3838

## Image Docker Hub

```bash
docker pull nourabaihammou/tsp-shiny-app:latest
```

## Tests automatisés

```bash
pip install -r requirements.txt
pytest -v
```

GitHub Actions lance les tests à chaque push et pull request sur `main`.

## Jenkins

1. Créer un job de type **Pipeline**.
2. Activer **Scrutation de l'outil de gestion de version** avec `H/2 * * * *`.
3. Choisir **Pipeline script from SCM**, puis **Git**.
4. URL : `https://github.com/nourafala/tsp-shiny-app.git`, branche `*/main`, script `Jenkinsfile`.
5. Ajouter l'identifiant `dockerhub-creds` (compte Docker Hub et token d'accès).

Étapes du pipeline : checkout, installation des dépendances, tests automatisés, build de l'image Docker, puis push vers Docker Hub.

## Déploiement

Railway construit l'application à partir du `Dockerfile` du dépôt GitHub (port 3838).

## Kubernetes (déploiement manuel, optionnel)

```bash
docker build -t tsp-shiny-app:v1 .
kubectl apply -f k8s/
kubectl get pods
kubectl get svc
```

URL locale NodePort : http://localhost:30838
