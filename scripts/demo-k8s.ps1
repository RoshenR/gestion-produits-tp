# Démonstration Kubernetes : déploiement, scaling, load balancing, résilience
# et persistance. Usage : pwsh scripts/demo-k8s.ps1
# (à lancer pendant l'enregistrement de la vidéo, ou pour régénérer les preuves)

$ErrorActionPreference = 'Continue'
$url = 'http://localhost:30080'

function Show-Step($titre) { Write-Host "`n===== $titre =====" -ForegroundColor Cyan }

function Test-LoadBalancing($n = 30) {
    1..$n | ForEach-Object { (Invoke-RestMethod "$url/version.php").hostname } |
        Group-Object | Sort-Object Name |
        ForEach-Object { '{0,4} requêtes -> {1}' -f $_.Count, $_.Name }
}

Show-Step "Cluster et contexte kubectl"
kubectl config current-context
kubectl get nodes -o wide

Show-Step "Ressources déployées"
kubectl get deployments,pods,services,pvc -o wide

Show-Step "Version servie"
Invoke-RestMethod "$url/version.php" | ConvertTo-Json -Compress

Show-Step "Historique des déploiements (CI/CD)"
kubectl rollout history deployment/gestion-produits

Show-Step "Scaling : 1 réplica"
kubectl scale deployment/gestion-produits --replicas=1
kubectl rollout status deployment/gestion-produits --timeout=120s
kubectl get pods -l app=gestion-produits
Test-LoadBalancing 10

Show-Step "Scaling : 3 réplicas"
kubectl scale deployment/gestion-produits --replicas=3
kubectl rollout status deployment/gestion-produits --timeout=120s
kubectl get pods -l app=gestion-produits
Show-Step "Load balancing sur 3 réplicas (30 requêtes)"
Test-LoadBalancing 30

Show-Step "Scaling : 5 réplicas"
kubectl scale deployment/gestion-produits --replicas=5
kubectl rollout status deployment/gestion-produits --timeout=120s
kubectl get pods -l app=gestion-produits
Test-LoadBalancing 30

Show-Step "Retour à 3 réplicas"
kubectl scale deployment/gestion-produits --replicas=3
kubectl rollout status deployment/gestion-produits --timeout=120s
kubectl get pods -l app=gestion-produits

Show-Step "Session partagée : connexion puis navigation sur plusieurs pods"
$s = New-Object Microsoft.PowerShell.Commands.WebRequestSession
Invoke-WebRequest "$url/auth.php" -Method Post -WebSession $s `
    -Body @{ US_login = 'admin'; US_password = 'password' } | Out-Null
1..6 | ForEach-Object {
    $page = Invoke-WebRequest "$url/home.php" -WebSession $s
    $nb = ([regex]::Matches($page.Content, 'produit\.php\?id=')).Count
    "requête $_ : page des produits affichée ($nb liens produit)"
}

Show-Step "Résilience : suppression d'un pod PHP"
$pod = kubectl get pods -l app=gestion-produits -o jsonpath='{.items[0].metadata.name}'
kubectl delete pod $pod --wait=false
Start-Sleep 2
kubectl get pods -l app=gestion-produits
kubectl rollout status deployment/gestion-produits --timeout=120s
kubectl get pods -l app=gestion-produits

Show-Step "Persistance : ajout d'un produit puis redémarrage du pod MySQL"
$lib = "Produit persistance $(Get-Date -Format 'HH:mm:ss')"
Invoke-WebRequest "$url/validation.php" -Method Post -WebSession $s `
    -Form @{ action = 'ajout_produit'; PRO_lib = $lib; PRO_prix = '12.50'; PRO_description = 'test K8s' } | Out-Null
"Produit ajouté via l'application : $lib"
kubectl exec deploy/mysql -- sh -c 'mysql -ugestion -pgestion gestion_produits -e "SELECT PRO_id, PRO_lib FROM produits ORDER BY PRO_id DESC LIMIT 3" 2>/dev/null'
kubectl rollout restart deployment/mysql
kubectl rollout status deployment/mysql --timeout=180s
Start-Sleep 5
kubectl get pods -l app=mysql
"Après redémarrage, le produit est toujours là :"
kubectl exec deploy/mysql -- sh -c 'mysql -ugestion -pgestion gestion_produits -e "SELECT PRO_id, PRO_lib FROM produits ORDER BY PRO_id DESC LIMIT 3" 2>/dev/null'
