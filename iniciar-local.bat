@echo off
setlocal
cd /d "%~dp0"
rem ===========================================================================
rem  ANPEREZ CONDOMINIOS - AMBIENTE LOCAL (Supabase em Docker + front)
rem  Nao apaga dado nenhum: nao roda db reset nem db push.
rem  O front usa front\.env.dev.local (modo "dev"), que aponta para 127.0.0.1:54321.
rem ===========================================================================
echo.
echo  ============================================================
echo   ANPEREZ CONDOMINIOS - AMBIENTE ATIVO: LOCAL (Docker)
echo  ============================================================
echo.
docker info >nul 2>&1
if errorlevel 1 (
    echo  [ERRO] Docker nao esta respondendo. Abra o Docker Desktop e rode de novo.
    goto :fim_erro
)
if not exist "front\.env.dev.local" (
    echo  [ERRO] front\.env.dev.local nao encontrado.
    goto :fim_erro
)
echo  [..] Subindo o Supabase local ^(se ja estiver no ar, o comando apenas confirma^)...
supabase start
if errorlevel 1 (
    echo  [ERRO] supabase start falhou. Veja a mensagem acima.
    goto :fim_erro
)
if not exist "front\node_modules" (
    echo  [..] Instalando dependencias do front...
    pushd front
    call npm install --no-audit --no-fund
    popd
)
start "" /min powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0abrir-navegador.ps1" -Url http://127.0.0.1:3000
pushd front
call npm run dev -- --mode dev
popd
endlocal & exit /b 0
:fim_erro
echo.
pause
endlocal & exit /b 1
