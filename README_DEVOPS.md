# TSP Shiny - DevOps

## Application locale

Construire et lancer avec Docker :

```bash
docker build -t tsp-shiny-app:v1 .
docker run --rm --name tsp-shiny-test -p 3838:3838 tsp-shiny-app:v1
```

Ouvrir ensuite : http://localhost:3838

## Kubernetes

```bash
kubectl apply -f k8s/
kubectl get pods
kubectl get svc
kubectl rollout status deployment/tsp-shiny-app --timeout=180s
```

URL locale NodePort : http://localhost:30838

## Jenkins

1. Dans Jenkins, cliquer sur **New Item**, choisir **Pipeline**, puis renseigner un nom.
2. Dans **Pipeline**, choisir **Pipeline script from SCM**.
3. Sélectionner **Git**, renseigner `https://github.com/nourafala/tsp-shiny-app.git`, et choisir la branche `main`.
4. Conserver `Jenkinsfile` comme fichier de script.
5. Configurer Jenkins avec Docker CLI et `kubectl` accessibles, ainsi qu'un kubeconfig vers docker-desktop ou le cluster Kubernetes cible.
6. Le pipeline exécute Checkout, build `tsp-shiny-app:v1`, puis `kubectl apply -f k8s/` et le redémarrage du Deployment.
Test automatique GitHub vers Jenkins.
