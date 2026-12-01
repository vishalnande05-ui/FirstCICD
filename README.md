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

## IIS manual deployment practice
1. Run frontend production build: `cd frontend && npm run build`
2. Copy contents of `frontend/dist` to `C:\inetpub\wwwroot\TaskManager`.
3. Create IIS site pointing to that folder, port `8086`.
4. Start backend on Windows (`cd backend && npm install && npm start`) listening on port `3000`.
5. For the frontend to call the API from IIS, rebuild with API URL:
   PowerShell: `$env:VITE_API_URL="http://localhost:3000"; npm run build`
   If accessed from another device, use your server IP instead of localhost. CORS is open for this learning app.

## API
GET `/api/health`, GET `/api/tasks`, POST `/api/tasks`, PATCH `/api/tasks/:id`, DELETE `/api/tasks/:id`.
