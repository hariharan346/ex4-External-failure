Write-Host "===== Namespace ====="
kubectl get ns exercise4

Write-Host ""
Write-Host "===== External Secret ====="
kubectl get externalsecret -n exercise4

Write-Host ""
Write-Host "===== Secret ====="
kubectl get secret -n exercise4

Write-Host ""
Write-Host "===== Pods ====="
kubectl get pods -n exercise4

Write-Host ""
Write-Host "===== Application Logs ====="
kubectl logs deployment/demo-app -n exercise4