@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

rem ===========================================================================
rem  ANPEREZ CONDOMINIOS - INICIALIZADOR COTIDIANO (DEV REMOTO)
rem ---------------------------------------------------------------------------
rem  Projeto: hjaknwsxarykuvjftbte (ANPEREZ CONDOMINIOS - DEV)
rem  Inicia SOMENTE o frontend Vite em http://127.0.0.1:3000.
rem  NAO inicia Docker, NAO inicia Supabase local, NAO executa migrations.
rem  NAO aponta para producao (aejuoiwxzzsxmhhizwau).
rem ===========================================================================

echo.
echo  ============================================================
echo   ANPEREZ CONDOMINIOS - AMBIENTE ATIVO: DEV
echo   Project Ref: hjaknwsxarykuvjftbte
echo   Frontend local - Supabase DEV remoto - sem Docker
echo  ============================================================
echo.

rem --- 1) trava de ambiente: confirmar Project Ref antes de qualquer acao ---
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\verificar-ref-supabase.ps1" -Esperado hjaknwsxarykuvjftbte
if errorlevel 1 (
    echo  [ERRO] Project Ref NAO confirmado. Nada foi iniciado.
    goto :fim_erro
)
echo  [ok] DEV confirmado: hjaknwsxarykuvjftbte

rem --- 2) configuracao do frontend ---
if not exist "front\.env.local" (
    echo  [ERRO] front\.env.local nao encontrado.
    echo         Copie front\.env.devremoto.example e renomeie para .env.local.
    goto :fim_erro
)
echo  [ok] Configuracao DEV encontrada: front\.env.local

rem --- 3) dependencias ---
if not exist "front\node_modules" (
    echo  [..] Instalando dependencias do frontend...
    pushd front
    call npm install --no-audit --no-fund
    popd
    if errorlevel 1 (
        echo  [ERRO] npm install falhou.
        goto :fim_erro
    )
)
echo  [ok] Dependencias disponíveis

rem --- 4) abrir navegador quando o Vite responder ---
if exist "%~dp0scripts\abrir-navegador.ps1" (
    start "" /min powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\abrir-navegador.ps1" -Url http://127.0.0.1:3000
)

rem --- 5) iniciar somente o frontend no modo DEV remoto ---
pushd front
call npm run dev
set CODIGO=%ERRORLEVEL%
popd
if not "%CODIGO%"=="0" (
    echo  [ERRO] O frontend encerrou com codigo %CODIGO%.
    goto :fim_erro
)

echo.
echo  Frontend encerrado. Nenhum servico Supabase local foi iniciado.
endlocal & exit /b 0

:fim_erro
echo.
echo  [ERRO] Inicializador DEV nao subiu. Verifique as mensagens acima.
endlocal & exit /b 1