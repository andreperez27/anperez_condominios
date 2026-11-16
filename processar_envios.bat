@echo off
setlocal
rem ============================================================
rem  ANPEREZ Condominios - processar documentos enviados pelo app
rem
rem  Baixa do bucket os envios com status "recebido", confere o
rem  conteudo (hash, tipo e competencia) e importa.
rem
rem  As credenciais ficam no .env.local na raiz (ignorado pelo
rem  Git): SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY e DATABASE_URL.
rem
rem  Uso: processar_envios.bat [id_do_condominio]
rem ============================================================
cd /d "%~dp0"

set CONDOMINIO_ID=%~1
if "%CONDOMINIO_ID%"=="" set CONDOMINIO_ID=11111111-1111-1111-1111-111111111111

rem acentos corretos na saida do Python
set PYTHONIOENCODING=utf-8

python -m scripts.importador pendentes --condominio-id %CONDOMINIO_ID%

echo.
pause
