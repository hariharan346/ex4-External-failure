kubectl delete namespace exercise4

helm uninstall external-secrets -n external-secrets

aws secretsmanager delete-secret `
  --secret-id database-password `
  --force-delete-without-recovery