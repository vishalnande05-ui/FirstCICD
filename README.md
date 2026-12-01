# DevOps Task Manager

A beginner full-stack app for CI/CD practice.

Stack: React + Vite frontend, Node.js + Express REST API, automated Node tests, GitHub Actions CI. Data is in-memory; restarting backend resets tasks.

## Local run
Install Node.js LTS.

Terminal 1:
```bash
cd backend
npm install
npm start
```
API: `http://localhost:3000/api/health`

Terminal 2:
```bash
cd frontend
npm install
npm run dev
```
Open Vite's URL (usually `http://localhost:5173`).

## Test and build
In backend folder: `npm test`
In frontend folder: `npm run build` (output: `frontend/dist`)

## GitHub CI
Create a GitHub repo, then from project root:
```bash
git init
git add .
git commit -m "Initial Task Manager"
git branch -M main
git remote add origin https://github.com/YOUR-USER/devops-task-manager.git
git push -u origin main
```
Open repo → Actions. Workflow runs backend tests and frontend production build on pushes and pull requests.

## Windows IIS target (this project)
- **1 IIS site only** (frontend): name `TaskManager`, path `C:\inetpub\wwwroot\TaskManager`, port **4000**
- **Node API** (not an IIS site): folder `C:\apps\TaskManagerApi`, port **3000**
- App URL: `http://9.169.192.166:4000`
- API health: `http://9.169.192.166:3000/api/health`

## GitHub Actions CD (deploy to IIS over SSH)
Workflow: `.github/workflows/cd-iis.yml`

For this **practice** repo, host/username/password are written directly in the workflow file (no GitHub Secrets). That is insecure — fine for learning only, never for real apps.

On every push to `main` it tests, builds with `VITE_API_URL=http://9.169.192.166:3000`, copies files over SSH, then creates/updates the IIS site and restarts the API.

Also open **Azure NSG / firewall** inbound TCP **4000** and **3000**.

## IIS manual deployment practice
1. On the Windows server (Admin PowerShell): `.\scripts\Setup-IIS.ps1`
2. Build frontend:  
   PowerShell: `$env:VITE_API_URL="http://9.169.192.166:3000"; cd frontend; npm install; npm run build`
3. Stage files under `C:\Temp\TaskManagerDeploy\frontend` (contents of `frontend/dist`) and `C:\Temp\TaskManagerDeploy\backend` (`package.json` + `server.js`), copy `scripts` too.
4. Run: `.\scripts\Deploy-App.ps1`

## API
GET `/api/health`, GET `/api/tasks`, POST `/api/tasks`, PATCH `/api/tasks/:id`, DELETE `/api/tasks/:id`.
