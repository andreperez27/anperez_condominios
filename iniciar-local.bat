@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

rem ===========================================================================
rem  ANPEREZ CONDOMINIOS - INICIA O AMBIENTE LOCAL
rem ===========================================================================
rem  Sobe o Supabase local (Docker) e o frontend (Vite) e deixa o app pronto
rem  para uso em http://127.0.0.1:3000
rem
rem  NAO apaga dado nenhum: este script nao roda `db reset` nem `db push`.
rem  Para recomecar o banco do zero, use (a parte destrutiva):
rem      supabase db reset
rem      powershell -ExecutionPolicy Bypass -File supabase\bootstrap\reset_local.ps1
rem
rem  Uso:  iniciar-local.bat
rem ===========================================================================

echo.
echo  =============================================================
echo   ANPEREZ CONDOMINIOS - AMBIENTE LOCAL
echo  =============================================================
echo.

rem ---------------------------------------------------------------- node ---
where node >nul 2>nul
if errorlevel 1 (
    echo  [ERRO] Node.js nao encontrado no PATH.
    echo         Instale o Node 20 ou superior e rode de novo.
    goto :fim_erro
)
for /f "tokens=*" %%v in ('node --version') do set NODE_VER=%%v
echo  [ok] Node !NODE_VER!

where npm >nul 2>nul
if errorlevel 1 (
    echo  [ERRO] npm nao encontrado no PATH.
    goto :fim_erro
)

rem ------------------------------------------------------------ supabase ---
where supabase >nul 2>nul
if errorlevel 1 (
    echo  [ERRO] Supabase CLI nao encontrado no PATH.
    echo         Instale com:  npm install -g supabase
    goto :fim_erro
)
for /f "tokens=*" %%v in ('supabase --version') do set SB_VER=%%v
echo  [ok] Supabase CLI !SB_VER!

rem -------------------------------------------------------------- docker ---
docker info >nul 2>&1
if errorlevel 1 (
    echo  [..] Docker nao esta respondendo - iniciando o Docker Desktop...
    if exist "C:\Program Files\Docker\Docker\Docker Desktop.exe" (
        start "" "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    ) else (
        echo  [ERRO] Docker Desktop nao encontrado em "C:\Program Files\Docker\Docker".
        goto :fim_erro
    )
    set /a ESPERA=0
    :aguarda_docker
    docker info >nul 2>&1
    if not errorlevel 1 goto docker_pronto
    set /a ESPERA+=5
    if !ESPERA! gtr 180 (
        echo  [ERRO] Docker nao respondeu em 180 segundos.
        goto :fim_erro
    )
    echo      ... aguardando o Docker (!ESPERA!s)
    call :espera 5
    goto :aguarda_docker
)
:docker_pronto
echo  [ok] Docker respondendo

rem ------------------------------------------------------- supabase local ---
rem O `supabase start` falha se o container do banco ainda esta em "starting"
rem (o CLI desiste). Por isso: espera a API responder e so entao chama.
echo  [..] Verificando a API local...
call :espera_api
if not errorlevel 1 goto :api_pronta

echo  [..] Subindo o Supabase local (pode demorar na primeira vez)...
set /a TENTATIVA=0
:sobe_stack
set /a TENTATIVA+=1
supabase start
if not errorlevel 1 goto :stack_ok
echo  [..] O stack ainda nao ficou pronto - aguardando e tentando de novo...
call :espera_api
if not errorlevel 1 goto :stack_ok
if !TENTATIVA! gtr 3 (
    echo  [ERRO] Nao foi possivel subir o Supabase local em 3 tentativas.
    echo         Veja a saida do "supabase start" acima.
    goto :fim_erro
)
call :espera 5
goto :sobe_stack

:stack_ok
:api_pronta
echo  [ok] Supabase local no ar

rem ------------------------------------------------------------ frontend ---
if not exist "front\node_modules" (
    echo  [..] Instalando as dependencias do frontend...
    pushd front
    call npm install --no-audit --no-fund
    if errorlevel 1 (
        popd
        echo  [ERRO] "npm install" falhou.
        goto :fim_erro
    )
    popd
    echo  [ok] Dependencias instaladas
) else (
    echo  [ok] Dependencias do frontend ja instaladas
)

if not exist "front\.env.local" (
    echo.
    echo  [AVISO] front\.env.local nao existe.
    echo          O app so funciona com a URL e a anon key do Supabase local.
    echo          Crie o arquivo com:
    echo              supabase status -o env
    echo          e copie VITE_SUPABASE_URL e VITE_SUPABASE_ANON_KEY.
    echo.
)

echo.
echo  =============================================================
echo   AMBIENTE LOCAL PRONTO
echo  =============================================================
echo    App      : http://127.0.0.1:3000
echo    API      : http://127.0.0.1:54321
echo    Studio   : http://127.0.0.1:54323
echo.
echo    Contas de teste (senha: teste12345)
echo      auditor@condA.test     - auditor do Condominio A
echo      sindico@condA.test     - sindico do Condominio A
echo      leitor@condA.test      - leitor do Condominio A
echo      leitor@condB.test      - leitor do Condominio B
echo      sempapel@test.test     - sem vinculo
echo.
echo    CTRL+C encerra o frontend.
echo  =============================================================
echo.

pushd front
call npm run dev
popd

echo.
echo  Frontend encerrado.
goto :fim

rem ===========================================================================
rem  ROTINAS
rem ===========================================================================

rem :espera <segundos> - espera sem depender do console (o `timeout` do
rem Windows falha quando a entrada esta redirecionada).
:espera
ping -n %~1 127.0.0.1 > nul
exit /b 0

rem :espera_api - espera a API local responder (no maximo ~2 minutos).
rem Retorna 0 se respondeu, 1 se nao respondeu.
:espera_api
set /a T=0
:loop_api
curl -s -f -o nul http://127.0.0.1:54321/auth/v1/health >nul 2>&1
if not errorlevel 1 exit /b 0
set /a T+=1
if !T! gtr 60 exit /b 1
call :espera 2
goto :loop_api

rem ===========================================================================
rem  SAIDAS
rem ===========================================================================
:fim_erro
echo.
echo  =============================================================
echo   AMBIENTE LOCAL NAO SUBIU - veja as mensagens acima.
echo  =============================================================
echo.
endlocal & exit /b 1

:fim
endlocal
exit /b 0
