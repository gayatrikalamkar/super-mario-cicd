# 🎮 Super Mario on EKS: GitHub Actions + Maven + SonarQube + Trivy + ArgoCD

## Flow

```
git push ─► GitHub Actions (ci-cd.yml)
            Maven build/test ─► SonarQube gate ─► Trivy (fs) ─► Docker build ─► Trivy (image) ─► push to Docker Hub
                                                                                     │
                                         commit new image tag to k8s/deployment.yaml ◄┘
                                                         │
                                          ArgoCD (in EKS) detects the commit ─► syncs ─► Mario is live
```

| Part | Tool |
|---|---|
| Infra (EKS) | Terraform, run by `infra.yml` (manual, apply/destroy) |
| CI | `ci-cd.yml` (replaces Jenkins) |
| CD | ArgoCD, installed on EKS by `infra.yml` |

## Layout

```
.github/workflows/ci-cd.yml   CI pipeline
.github/workflows/infra.yml   EKS + ArgoCD create / destroy
EKS-TF/                       Terraform for EKS (backend.tf needs YOUR bucket name)
k8s/                          deployment.yaml, service.yaml (watched by ArgoCD)
argocd/application.yaml       ArgoCD Application
pom.xml, src/                 Maven module (Sonar + JaCoCo)
Dockerfile
```

## Steps

**1. Prerequisites (one time)**
- Accounts: GitHub, Docker Hub (create an access token), AWS (IAM user with EKS/EC2/VPC/IAM/S3 rights).
- In the AWS console create an S3 bucket in `ap-southeast-1` (globally unique name), then put that name in `EKS-TF/backend.tf` (`bucket = "..."`).
- Create an IAM user with an access key. Use the same user's keys later on your own machine for `kubectl`, because it becomes the cluster admin.

**2. SonarQube server**: launch an Ubuntu EC2 (t3.medium, `ap-southeast-1`), open inbound port **9000** in its security group, then:
```bash
sudo apt update -y && sudo apt install docker.io -y
sudo sysctl -w vm.max_map_count=262144
sudo docker run -d --name sonarqube --restart unless-stopped -p 9000:9000 sonarqube:lts-community
```
Open `http://<EC2-PUBLIC-IP>:9000` (login `admin`/`admin`, change the password) → **Create project** manually, key `super-mario` → **My Account → Security → Generate token** (copy it).

**3. Create the GitHub repo and add secrets**: create an empty repo, then **Settings → Secrets and variables → Actions** and add:

| Secret | Value |
|---|---|
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` | IAM user keys |
| `DOCKERHUB_USERNAME` / `DOCKERHUB_TOKEN` | Docker Hub user and access token |
| `SONAR_HOST_URL` | `http://<EC2-PUBLIC-IP>:9000` |
| `SONAR_TOKEN` | token from step 2 |

**4. Push the project** (the `profile = "eks"` lines were removed from `EKS-TF` so it works with GitHub secrets):
```bash
git init -b main && git add . && git commit -m "init"
git remote add origin https://github.com/<you>/<repo>.git
git push -u origin main
```
This triggers the CI pipeline. It builds, scans, pushes `<dockerhub-user>/super-mario:<sha>` and updates `k8s/deployment.yaml`.

**5. Create EKS + ArgoCD**: **Actions → Infra (EKS + ArgoCD) → Run workflow → `apply`** (about 15 to 20 minutes). It runs Terraform, installs ArgoCD, and registers `argocd/application.yaml` pointing at your repo.

**6. Open ArgoCD and the game** (from any machine with the AWS CLI and kubectl):
```bash
aws eks update-kubeconfig --name EKS_CLOUD --region ap-southeast-1
kubectl -n argocd get svc argocd-server                       # EXTERNAL-IP → https://<it>
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d   # user: admin
kubectl get svc mario-service                                 # EXTERNAL-IP → http://<it>
```

**7. Test the loop**: change anything under `src/` (or the Dockerfile), push to `main`, watch Actions run, then watch ArgoCD sync the new image tag.

**8. Clean up (avoid AWS charges)**: **Actions → Infra → Run workflow → `destroy`**. It deletes the load balancers first, then runs `terraform destroy`. Also stop or terminate the SonarQube EC2.

## Notes
- **Private repo?** ArgoCD needs credentials to read it (Settings → Repositories in the ArgoCD UI), or keep the repo public.
- **Branch protection on `main`** will block the pipeline's manifest commit; allow the GitHub Actions bot or use a separate deploy branch.
- **Trivy** blocks on CRITICAL for the image and HIGH/CRITICAL for source. To tighten the image scan, set `severity: HIGH,CRITICAL` in `ci-cd.yml`. The Dockerfile/k8s config scan only reports.
- The `src/` Maven module is a small placeholder so Maven, Sonar and JaCoCo have code to process. The game itself comes from the base image in `Dockerfile`. Swap in your own game source when you have it.
- Never commit AWS keys. They live only in GitHub secrets.

END OF THE FILE
