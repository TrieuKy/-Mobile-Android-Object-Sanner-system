$ErrorActionPreference = "Stop"

Write-Host "=== English Vision 6 Backend (FastAPI + YOLO11) ===" -ForegroundColor Cyan
Set-Location $PSScriptRoot

if (-not (Test-Path ".\.venv\Scripts\python.exe")) {
    Write-Host "Dang tao moi truong ao Python..." -ForegroundColor Yellow
    python -m venv .venv
    .\.venv\Scripts\python.exe -m pip install --upgrade pip
    .\.venv\Scripts\python.exe -m pip install -r requirements.txt
}

Write-Host "Dang chay Alembic migration..." -ForegroundColor Yellow
.\.venv\Scripts\alembic.exe upgrade head

Write-Host "Khoi dong FastAPI tai http://0.0.0.0:8000 (Swagger: http://localhost:8000/docs)" -ForegroundColor Green
.\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000 --reload
