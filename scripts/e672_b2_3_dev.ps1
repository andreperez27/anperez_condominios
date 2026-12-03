# =============================================================================
# E6.7.2-B2.3 - APLICACAO DAS CORRECOES NO DEV E EXECUCAO DA BATERIA
# -----------------------------------------------------------------------------
# A senha do Postgres do DEV e lida do terminal com Read-Host -AsSecureString,
# fica apenas em memoria e e passada aos processos filhos por variavel de
# ambiente. Nao e gravada em arquivo, nao aparece em log e e limpa no finally.
# O Project Ref e confirmado antes de qualquer conexao. PROD nunca e usado.
#
# Ordem:
#   1. Aplica 20261201000050 (pendencias) e 20261201000100 (RPC), se ausentes.
#   2. Confere ledger, md5, owner, SECURITY DEFINER, search_path e grants.
#   3. Confere colunas/FKs/indices de pendencias, RLS+FORCE e triggers.
#   4. Roda a bateria test_b2_promocao_staging.py (47 cenarios) no DEV.
#   5. Compara residuos antes/depois (somente leitura).
#
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File scripts\e672_b2_3_dev.ps1
# =============================================================================

$ErrorActionPreference = 'Stop'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$Md5Local = '1b651db4a35153da044eefd26bcadcc7'
$Raiz = Split-Path -Parent $PSScriptRoot
$Evidencias = Join-Path $Raiz 'dados_trabalho\e672_b2'
New-Item -ItemType Directory -Force -Path $Evidencias | Out-Null
$Log = Join-Path $Evidencias 'b2_3_dev.log'

$Migracoes = @(
    @{ Versao = '20261201000050'; Nome = 'b2_3_pendencias_vinculo_processamento' },
    @{ Versao = '20261201000100'; Nome = 'b2_3_correcoes_promocao' }
)

function Confirmar-Ref {
    $json = (& supabase projects list -o json | Out-String)
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao consultar projetos do Supabase.' }
    $projetos = $json | ConvertFrom-Json
    if ($projetos -is [array]) { $alvo = @($projetos) | Where-Object { $_.ref -eq $RefDev } | Select-Object -First 1 }
    else { $alvo = @($projetos.projects) | Where-Object { $_.ref -eq $RefDev } | Select-Object -First 1 }
    if (-not $alvo) { throw "Project Ref $RefDev nao encontrado - operacao abortada." }
    if ($alvo.ref -eq $RefProd) { throw 'PROJECT REF DE PRODUCAO - operacao proibida.' }
    Write-Host "PROJECT REF CONFIRMADO: $($alvo.ref) | $($alvo.name) | $($alvo.region) | $($alvo.status)"
}

$senha = $null
try {
    Set-Location $Raiz
    Confirmar-Ref

    $segura = Read-Host -AsSecureString 'Senha do Postgres do DEV (nao sera exibida nem gravada)'
    $ponteiro = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($segura)
    try { $senha = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ponteiro) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ponteiro); $segura.Dispose() }
    if ([string]::IsNullOrEmpty($senha)) { throw 'Senha vazia - execucao cancelada.' }

    $env:PGPASSWORD = $senha
    $env:B2_TEST_DB_HOST = 'db.hjaknwsxarykuvjftbte.supabase.co'
    $env:B2_TEST_DB_PORT = '5432'
    $env:B2_TEST_DB_USER = 'postgres'
    $env:B2_TEST_DB_NAME = 'postgres'
    $env:B2_TEST_DB_TIMEOUT = '20'
    $env:B2_TEST_DB_REMOTO = '1'
    $env:B2_MIGRACOES = ($Migracoes | ConvertTo-Json -Compress)

    Write-Host "`nAplicando as migrations B2.3 no DEV (se necessario)...`n"
    $aplicacao = @'
import json, os
from pathlib import Path
import psycopg2

cfg = {"host": os.environ["B2_TEST_DB_HOST"], "port": int(os.environ["B2_TEST_DB_PORT"]),
       "user": os.environ["B2_TEST_DB_USER"], "password": os.environ["PGPASSWORD"],
       "dbname": os.environ["B2_TEST_DB_NAME"], "connect_timeout": 20}
migracoes = json.loads(os.environ["B2_MIGRACOES"])
raiz = Path(os.environ["B2_RAIZ"])

c = psycopg2.connect(**cfg)
c.autocommit = False
cur = c.cursor()
for m in migracoes:
    versao, nome = m["Versao"], m["Nome"]
    arquivo = raiz / "supabase" / "migrations" / f"{versao}_{nome}.sql"
    sql = arquivo.read_bytes().decode("utf-8")
    cur.execute("select version from supabase_migrations.schema_migrations where version=%s", (versao,))
    if cur.fetchone():
        print("MIGRATION_JA_APLICADA", versao)
    else:
        cur.execute(sql)
        cur.execute(
            "insert into supabase_migrations.schema_migrations (version, name, statements)"
            " values (%s, %s, array[]::text[]) on conflict (version) do nothing",
            (versao, nome),
        )
        c.commit()
        print("MIGRATION_APLICADA", versao)
cur.execute("select md5(pg_get_functiondef('public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure))")
print("MD5_FUNCAO", cur.fetchone()[0])
c.rollback()
c.close()
'@
    $env:B2_RAIZ = $Raiz
    $aplicacao | python -
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao aplicar as migrations no DEV.' }

    $verificacao = @'
import os
import psycopg2
cfg = {"host": os.environ["B2_TEST_DB_HOST"], "port": int(os.environ["B2_TEST_DB_PORT"]),
       "user": os.environ["B2_TEST_DB_USER"], "password": os.environ["PGPASSWORD"],
       "dbname": os.environ["B2_TEST_DB_NAME"], "connect_timeout": 20}
c = psycopg2.connect(**cfg)
cur = c.cursor()

def um(sql, p=()):
    cur.execute(sql, p)
    return cur.fetchone()[0]

cur.execute("select md5(pg_get_functiondef('public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure))")
print("MD5_FUNCAO", cur.fetchone()[0])
cur.execute("select count(*) from supabase_migrations.schema_migrations"
            " where version in ('20261201000050','20261201000100')")
print("LEDGER", cur.fetchone()[0])
cur.execute("select prosecdef, pg_get_userbyid(proowner), proconfig"
            " from pg_proc where oid='public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure")
secdef, owner, config = cur.fetchone()
print("FUNCAO secdef=%s owner=%s config=%s" % (secdef, owner, config))
cur.execute("select coalesce(array_to_string(proacl,' | '),'(null)')"
            " from pg_proc where oid='public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure")
print("ACL", cur.fetchone()[0])
for papel in ("anon", "authenticated"):
    print("EXEC_%s" % papel, um("select has_function_privilege(%s,"
          "'public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure,'execute')", (papel,)))
cur.execute("select relrowsecurity, relforcerowsecurity from pg_class"
            " where oid='public.pendencias'::regclass")
print("RLS_PENDENCIAS", cur.fetchone())
cur.execute("select column_name from information_schema.columns where table_schema='public'"
            " and table_name='pendencias' and column_name in"
            " ('processamento_id','processamento_item_id','motivo') order by column_name")
print("COLUNAS_PENDENCIAS", [x[0] for x in cur.fetchall()])
cur.execute("select conname, convalidated, confdeltype from pg_constraint"
            " where conrelid='public.pendencias'::regclass and conname in"
            " ('pendencias_processamento_condominio_fkey','pendencias_item_condominio_fkey')"
            " order by conname")
print("FKS_PENDENCIAS", cur.fetchall())
cur.execute("select indexname from pg_indexes where schemaname='public' and tablename='pendencias'"
            " and indexname in ('ix_pendencias_processamento','ix_pendencias_processamento_item',"
            "'ix_pendencias_item_aberta') order by indexname")
print("INDICES_PENDENCIAS", [x[0] for x in cur.fetchall()])
cur.execute("select tgname from pg_trigger t join pg_class c on c.oid=t.tgrelid"
            " where c.relname in ('processamento_decisoes','promocao_execucoes')"
            " and not t.tgisinternal order by tgname")
print("TRIGGERS_APPEND_ONLY", [x[0] for x in cur.fetchall()])
cur.execute("select count(*) from public.staging_lancamentos")
print("RESIDUO_ANTES_STAGING", cur.fetchone()[0])
cur.execute("select count(*) from public.processamento_decisoes")
print("RESIDUO_ANTES_DECISOES", cur.fetchone()[0])
cur.execute("select count(*) from public.promocao_execucoes")
print("RESIDUO_ANTES_EXECUCOES", cur.fetchone()[0])
c.rollback()
c.close()
'@
    $verificacaoSaida = ($verificacao | python - | Out-String)
    Write-Host $verificacaoSaida
    if ($verificacaoSaida -notmatch 'MD5_FUNCAO\s+([0-9a-f]{32})') { throw 'Nao foi possivel ler o md5 da funcao no DEV.' }
    $md5Dev = $Matches[1]
    if ($md5Dev -ne $Md5Local) { throw "MD5 no DEV ($md5Dev) difere do Local ($Md5Local) - operacao abortada." }
    if ($verificacaoSaida -notmatch "FUNCAO secdef=True owner=app_owner config=\['search_path=public, extensions, pg_temp'\]") {
        throw 'Seguranca da funcao no DEV difere do contrato (secdef/owner/search_path).'
    }
    if ($verificacaoSaida -notmatch 'EXEC_anon False') { throw 'anon nao deveria executar a RPC no DEV.' }
    if ($verificacaoSaida -notmatch 'EXEC_authenticated True') { throw 'authenticated deveria executar a RPC no DEV.' }
    if ($verificacaoSaida -notmatch 'RLS_PENDENCIAS \(True, True\)') { throw 'pendencias sem RLS+FORCE no DEV.' }

    $antesStaging = if ($verificacaoSaida -match 'RESIDUO_ANTES_STAGING\s+(\d+)') { [int]$Matches[1] } else { -1 }
    $antesDecisoes = if ($verificacaoSaida -match 'RESIDUO_ANTES_DECISOES\s+(\d+)') { [int]$Matches[1] } else { -1 }
    $antesExecucoes = if ($verificacaoSaida -match 'RESIDUO_ANTES_EXECUCOES\s+(\d+)') { [int]$Matches[1] } else { -1 }

    Write-Host "`nExecutando 47 cenarios da B2 no DEV. Log: $Log`n"
    & python -m pytest 'scripts/importador/tests/test_b2_promocao_staging.py' -v *>&1 |
        Tee-Object -FilePath $Log
    $codigo = $LASTEXITCODE

    $texto = Get-Content $Log -Raw
    $passou = ([regex]::Matches($texto, ' PASSED ')).Count
    $falhou = ([regex]::Matches($texto, ' FAILED ')).Count
    $pulou = ([regex]::Matches($texto, ' SKIPPED ')).Count
    Write-Host "`nRESUMO: passed=$passou failed=$falhou skipped=$pulou"

    $checagem = @'
import os
import psycopg2
cfg = {"host": os.environ["B2_TEST_DB_HOST"], "port": int(os.environ["B2_TEST_DB_PORT"]),
       "user": os.environ["B2_TEST_DB_USER"], "password": os.environ["PGPASSWORD"],
       "dbname": os.environ["B2_TEST_DB_NAME"], "connect_timeout": 20}
c = psycopg2.connect(**cfg)
cur = c.cursor()
cur.execute("select count(*) from public.staging_lancamentos")
stag = cur.fetchone()[0]
cur.execute("select count(*) from public.processamento_decisoes")
decis = cur.fetchone()[0]
cur.execute("select count(*) from public.promocao_execucoes")
execs = cur.fetchone()[0]
cur.execute("select count(*) from public.condominios where nome in ('COND B2','COND B2 B','COND ISO','COND P ISO')")
conds = cur.fetchone()[0]
cur.execute("select count(*) from public.perfis where email like 'b2-%@example.invalid'"
            " or email in ('b2b@example.invalid','leitor@example.invalid','iso@example.invalid','iso-p@example.invalid')")
perfis = cur.fetchone()[0]
c.rollback(); c.close()
print("RESIDUO_DEPOIS staging=%d decisoes=%d execucoes=%d condominios=%d perfis=%d"
      % (stag, decis, execs, conds, perfis))
'@
    $checagemSaida = ($checagem | python - | Out-String)
    Write-Host $checagemSaida
    $codigoChecagem = $LASTEXITCODE

    if ($checagemSaida -notmatch 'RESIDUO_DEPOIS staging=(\d+) decisoes=(\d+) execucoes=(\d+) condominios=(\d+) perfis=(\d+)') {
        throw 'Nao foi possivel ler o resumo de residuos no DEV.'
    }
    $depoisStaging = [int]$Matches[1]; $depoisDecisoes = [int]$Matches[2]
    $depoisExecucoes = [int]$Matches[3]
    $resConds = [int]$Matches[4]; $resPerfis = [int]$Matches[5]
    if ($depoisStaging -ne $antesStaging -or $depoisDecisoes -ne $antesDecisoes -or $depoisExecucoes -ne $antesExecucoes) {
        throw "Residuos no DEV: staging $antesStaging->$depoisStaging, decisoes $antesDecisoes->$depoisDecisoes, execucoes $antesExecucoes->$depoisExecucoes."
    }
    if ($resConds -ne 0 -or $resPerfis -ne 0) {
        throw "Fixture residual no DEV: condominios=$resConds perfis=$resPerfis."
    }

    if ($codigo -ne 0 -or $falhou -gt 0 -or $pulou -gt 0 -or $codigoChecagem -ne 0) {
        throw "Execucao NAO aprovada (exit=$codigo failed=$falhou skipped=$pulou checagem=$codigoChecagem)."
    }
    Write-Host 'EXECUCAO CONCLUIDA: bateria aprovada no DEV, sem skips.'
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}
finally {
    if ($senha) { $senha = $null }
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_HOST -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_PORT -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_USER -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_NAME -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_TIMEOUT -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_REMOTO -ErrorAction SilentlyContinue
    Remove-Item Env:B2_MIGRACOES -ErrorAction SilentlyContinue
    Remove-Item Env:B2_RAIZ -ErrorAction SilentlyContinue
    [GC]::Collect()
}
