#!/usr/bin/env pwsh
# ============================================================================
# RODA A BATERIA COMPLETA DE TESTES DE SEGURANCA
# ============================================================================
# Uso:  pwsh -File supabase\tests\run_tests.ps1
#
# Requer o ambiente local no ar (supabase start) e o bootstrap ja executado
# (supabase\bootstrap\reset_local.ps1).
#
# Qualquer falha de seguranca FAZ O BUILD FALHAR (exit code 1).
# ============================================================================

$ErrorActionPreference = 'Stop'

$Raiz = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $Raiz

$Container = if ($env:SUPABASE_DB_CONTAINER) {
    $env:SUPABASE_DB_CONTAINER
} else {
    'supabase_db_anperez_condominios'
}

# Baterias pgTAP (dependem de 00_preparacao, que cria os usuarios de teste).
$Testes = @(
    '00_preparacao.test.sql',
    '01_leitor_tabela_detalhe.test.sql',
    '02_granularidade_limiar.test.sql',
    '03_isolamento_condominios.test.sql',
    '04_papeis_importador_anexos.test.sql',
    '06_matriz_views.test.sql',
    '07_matriz_funcoes.test.sql',
    '09_cobertura_fase1.test.sql',
    # Fase 1.2 (13/11/2026): tenant, janela PUBLIC, conciliacao, auditoria
    # hibrida, purga e privilegios do app_owner
    '10_integridade_tenant.test.sql',
    '11_janela_public.test.sql',
    '12_conciliacao_criterios.test.sql',
    '13_auditoria_hibrida.test.sql',
    '14_purga_acesso_log.test.sql',
    '15_privilegios_app_owner.test.sql',
    '16_estado_competencia.test.sql',
    '17_meus_condominios.test.sql',
    '18_conciliacao_leitura.test.sql',
    '19_tolerancia.test.sql',
    '20_inicializacao_visibilidade.test.sql',
    # Etapa B (15/11/2026): saldo por fundo, composicao do balancete e
    # caixa local (a fixture ficticia entra na transacao do teste)
    '21_saldos_caixa_local.test.sql',
    # Etapa C (15/11/2026): aplicacoes financeiras e cobertura de documentos
    '22_aplicacoes_cobertura.test.sql',
    # Etapa F2 (15/11/2026): envio de documentos pelo app
    '23_envio_documentos.test.sql',
    # Etapa P2.5b (24/11/2026): schema e RLS da ingestao documental
    '28_ingestao_metadados.test.sql'
)

# Verificacoes AUTOCONTIDAS (SQL puro, sem pgtap, sem usuario, sem dado).
# O teste de drift roda no LOCAL e no REMOTO sem adaptation: ele le a
# lista permitida do proprio banco (public.config_grants_permitidos).
$TestesAutocontidos = @(
    '05_drift_grants.test.sql'
)

function Invoke-Psql {
    param([string]$Sql, [switch]$NaoFalhar, [string]$Usuario = 'postgres')

    $ErrorActionPreference = 'Continue'

    # `.ToString()` em cada item: o PowerShell embrulha a saida de stderr do
    # psql em ErrorRecord, e a formatacao padrao ("NativeCommandError")
    # polui a saida com a palavra "ERROR" mesmo quando o teste passou.
    $saida = $Sql | docker exec -i $Container psql -U $Usuario -d postgres -q -v ON_ERROR_STOP=1 2>&1 |
              ForEach-Object { $_.ToString() }
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'

    if ($codigo -ne 0 -and -not $NaoFalhar) {
        $saida | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        throw "psql falhou (exit $codigo)"
    }
    return $saida
}

# Envia um ARQUIVO SQL ao psql sem passar pelo pipe do PowerShell.
#
# Por que nao usar o pipe: o PS 5.1 escreve texto no pipe na codificacao do
# console (ANSI) e o Get-Content sem -Encoding le como ANSI tambem. O
# resultado: todo acento dos arquivos virava "?" no banco. Isso nao quebrava
# nenhuma logica (eram comentarios), mas quebrou a verificacao de
# idempotencia, que compara as definicoes das funcoes (comentarios inclusos)
# antes e depois de reaplicar as migrations.
#
# Aqui o arquivo vai por `docker cp` (bytes integros) e o psql roda com -f.
function Invoke-PsqlArquivo {
    param([string]$Caminho, [switch]$NaoFalhar, [string]$Usuario = 'postgres')

    $ErrorActionPreference = 'Continue'

    $nome = Split-Path $Caminho -Leaf
    docker cp $Caminho ("$Container`:/tmp/$nome") | Out-Null

    $saida = docker exec $Container psql -U $Usuario -d postgres -q -v ON_ERROR_STOP=1 -f "/tmp/$nome" 2>&1 |
              ForEach-Object { $_.ToString() }
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'

    if ($codigo -ne 0 -and -not $NaoFalhar) {
        $saida | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        throw "psql falhou no arquivo $nome (exit $codigo)"
    }
    return $saida
}

# As migrations que a secao de idempotencia reaplica, EM ORDEM CRONOLOGICA.
#
# A lista precisa ser completa e ordenada: a 01800 (Etapa 7) recria as 5 views
# financeiras SEM o `coalesce`, e a 02100 (Fase 1) recria as mesmas views COM
# ele. Sem a 02100 na lista, a reaplicacao da 01800 tiraria o `coalesce` e a
# verificacao acusaria "reaplicacao mudou o estado" - foi exatamente o que
# aconteceu na primeira rodada da Fase 1 (a verificacao pegou o conflito).
$MigrationsIdempotentes = @(
    '20261112001700_fase0_rpc_permissao.sql',
    '20261112001800_fase0_views_limiar.sql',
    '20261112001900_fase0_revoga_grants_permitidos.sql',
    '20261113002000_fase0_rls_pendencias.sql',
    '20261113002100_fase0_agregados_coalesce.sql',
    '20261113002200_fase0_storage_policy_update.sql',
    '20261113002300_fase0_storage_privilegios_anon.sql',
    '20261113002400_fase0_storage_privilegios_anon_buckets.sql',
    # Fase 1.2 (13/11/2026)
    '20261113002450_fase0_default_privileges_public.sql',
    '20261113002500_fase0_integridade_tenant_rpcs.sql',
    '20261113002550_fase0_privilegios_app_owner.sql',
    '20261113002600_fase0_conciliacao_criterios.sql',
    '20261113002650_fase0_auditoria_hibrida.sql',
    '20261114002700_fase0_estado_competencia.sql',
    '20261114002800_fase0_v_meus_condominios.sql',
    '20261114002900_fase0_v_conciliacao_leitura.sql',
    '20261114003000_fase0_catalogo_granularidade.sql',
    '20261114003010_fase0_inicializa_visibilidade.sql',
    # Etapa B (15/11/2026)
    '20261115003100_fase0_saldos_fundos_competencia.sql',
    '20261115003200_fase0_caixa_local.sql',
    '20261115003300_fase0_composicao_balancete.sql',
    # Etapa C (15/11/2026)
    '20261115003400_fase0_fundo_origem_aplicacao.sql',
    '20261115003500_fase0_aplicacao_financeira.sql',
    '20261115003600_fase0_documentos_competencia.sql',
    # Etapa F2 (15/11/2026)
    '20261115010000_fase0_enum_status_recebido_recusado.sql',
    '20261115010100_fase0_documentos_bucket.sql',
    '20261115010200_fase0_fontes_importacao_envio.sql',
    '20261115010300_fase0_rpc_envio_documento.sql',
    '20261115010400_fase0_view_documentos_competencia.sql',
    # Etapa 36 (17/11/2026): o historico do BTG e o saldo repetido (a view
    # v_saldos_aplicacoes ganha colunas NO FIM - por isso ela entra aqui,
    # DEPOIS da 03500 que a recria sem elas)
    '20261117010000_fase0_btg_historico_saldo_repetido.sql'
)

# Snapshot textual de TUDO que vive no schema public (definicoes + grants).
# Serve de comparacao: se a reaplicacao mudar alguma coisa, o build quebra.
#
# O schema `storage` entra com um carater PROPRIO (as 4 policies do bucket e
# os flags de RLS das duas tabelas) e NAO com o `relacl` cru: a plataforma
# reescreve os ACLs do storage a cada inicializacao do projeto, e compara-los
# aqui geraria falso positivo de idempotencia. O ACL do `anon` e verificado
# pelos testes de drift (T47/T48), que medem o estado real e nao uma
# comparacao antes/depois.
$SqlSnapshot = @'
select 'fn|' || p.proname || '|' || pg_get_functiondef(p.oid) || '|' || coalesce(p.proacl::text, '-') || '|' || pg_get_userbyid(p.proowner)
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
union all
select 'rel|' || c.relname || '|' || coalesce(c.relacl::text, '-') || '|' ||
       coalesce(pg_get_viewdef(c.oid, true), '-') || '|' || pg_get_userbyid(c.relowner)
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and c.relkind in ('r', 'v', 'm', 'S')
union all
select 'rls|' || c.relname || '|' || c.relrowsecurity::text || '|' || c.relforcerowsecurity::text
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and c.relkind = 'r'
union all
select 'pol|' || p.polname || '|' || p.polcmd::text || '|' || p.polroles::text || '|' ||
       coalesce(pg_get_expr(p.polqual, p.polrelid), '-') || '|' ||
       coalesce(pg_get_expr(p.polwithcheck, p.polrelid), '-')
  from pg_policy p
  join pg_class c on c.oid = p.polrelid
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
union all
select 'trg|' || t.tgname || '|' || t.tgrelid::regclass::text || '|' || t.tgtype::text
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and not t.tgisinternal
union all
select 'acl|' || pg_get_userbyid(d.defaclrole) || '|' || coalesce(n2.nspname, '-') || '|' ||
       d.defaclobjtype::text || '|' || d.defaclacl::text
  from pg_default_acl d
  left join pg_namespace n2 on n2.oid = d.defaclnamespace
union all
select 'stg|' || c.relname || '|' ||
       coalesce((select string_agg(
                   p.polcmd::text || ' / ' || p.polroles::text || ' / ' ||
                   coalesce(pg_get_expr(p.polqual, p.polrelid), '-') || ' / ' ||
                   coalesce(pg_get_expr(p.polwithcheck, p.polrelid), '-'),
                   ' ;; ' order by p.polname)
                  from pg_policy p where p.polrelid = c.oid), '-') || '|' ||
       c.relrowsecurity::text || '|' || c.relforcerowsecurity::text
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'storage'
   and c.relname in ('objects', 'buckets')
order by 1;
'@

$falhas = 0
$total  = 0

# ----------------------------------------------------------------------------
# INSTRUMENTACAO: track_functions = 'all'
# ----------------------------------------------------------------------------
# A secao de cobertura de funcoes (08) prova que TODA funcao de producao foi
# EXECUTADA de verdade - a prova vem de pg_stat_user_functions, que so conta
# chamada quando o track_functions esta ligado.
#
# O postgres local NAO e superusuario (so o supabase_admin e), e por isso a
# ligacao e feita com ALTER SYSTEM + reload, como superuser.
# `pg_stat_reset()` zera os contadores: so o que rodar a partir daqui conta.
Write-Host ''
Write-Host '=== instrumentacao: track_functions = all ===' -ForegroundColor Cyan

$saidaInstr = Invoke-Psql "alter system set track_functions = 'all';
select pg_reload_conf();
select pg_stat_reset();" -Usuario 'supabase_admin' -NaoFalhar
$saidaInstr | ForEach-Object { Write-Host $_ }

$total++
if ($LASTEXITCODE -ne 0) {
    $falhas++
    Write-Host 'FALHOU: instrumentacao (track_functions)' -ForegroundColor Red
} else {
    Write-Host 'OK: instrumentacao (track_functions = all)' -ForegroundColor Green
}

# ----------------------------------------------------------------------------
# FIXTURES (Etapa B) - copiadas para dentro do container
# ----------------------------------------------------------------------------
# O teste 21 carrega a fixture ficticia com `\i /tmp/fixtures/...` DENTRO da
# transacao do teste (que termina em rollback): nada sobra no banco.
# A fixture e' 100% ficticia e fica em `supabase\fixtures\` - fora de
# `migrations\` (dado de negocio nunca vai em migration).
Write-Host ''
Write-Host '=== fixtures: copiando para o container ===' -ForegroundColor Cyan

docker exec $Container mkdir -p /tmp/fixtures | Out-Null
$pastaFixtures = Join-Path (Split-Path -Parent $PSScriptRoot) 'fixtures'
if (Test-Path $pastaFixtures) {
    Get-ChildItem (Join-Path $pastaFixtures '*.sql') | ForEach-Object {
        docker cp $_.FullName ($Container + ':/tmp/fixtures/' + $_.Name) | Out-Null
        Write-Host "   $($_.Name)"
    }
}

foreach ($t in $Testes) {
    $caminho = Join-Path $PSScriptRoot $t
    Write-Host ''
    Write-Host "=== $t ===" -ForegroundColor Cyan

    # A preparacao (usuarios de teste, helpers, fixtures) roda ANTES de cada
    # bateria: um `supabase db reset` apaga as funcoes de teste, e as
    # baterias dependem delas.
    if ($t -ne '00_preparacao.test.sql') {
        Invoke-PsqlArquivo $caminho | Out-Null
        # A fixture do B vem ANTES da limpeza: `test_limpar_dados` apaga
        # competencias e fontes de importacao.
        # Ordem importa: `test_limpar_dados` apaga competencias e fontes
        # de importacao (inclusive as do condominio B), entao a fixture do
        # B vem DEPOIS da limpeza.
        Invoke-Psql "select public.test_limpar_dados();
select public.test_criar_fixture_cond_b();
select public.test_criar_lancamentos_fixture();
select public.test_criar_fixture_matriz();" | Out-Null
    }

    $saida = Invoke-PsqlArquivo $caminho
    $saida | ForEach-Object { Write-Host $_ }

    # Conta os "ok" e "not ok" do pgTAP.
    # A saida do psql vem como array de linhas; o join garante uma unica
    # string para o regex.
    $texto = ($saida | Out-String)
    $ok    = ([regex]::Matches($texto, '(?m)^\s*ok\s+\d+')).Count
    $notOk = ([regex]::Matches($texto, '(?m)^\s*not ok\s+\d+')).Count
    $total += $ok
    $falhas += $notOk

    if ($notOk -gt 0) {
        Write-Host "FALHOU: $notOk teste(s) em $t" -ForegroundColor Red
    } else {
        Write-Host "OK: $ok teste(s) em $t" -ForegroundColor Green
    }
}

# ----------------------------------------------------------------------------
# VERIFICACOES AUTOCONTIDAS (drift de grants)
# ----------------------------------------------------------------------------
# Nao dependem de 00_preparacao: nao criam usuario, nao criam dado, e
# rodam no remoto com o MESMO arquivo.
foreach ($t in $TestesAutocontidos) {
    $caminho = Join-Path $PSScriptRoot $t
    Write-Host ''
    Write-Host "=== $t (autocontido) ===" -ForegroundColor Cyan

    $saidaAc = Invoke-PsqlArquivo $caminho -NaoFalhar
    $saidaAc | ForEach-Object { Write-Host $_ }

    $textoAc = ($saidaAc | Out-String)
    # O prefixo "psql:<arquivo>:<linha>:" aparece quando o SQL roda com -f;
    # o regex aceita os dois formatos.
    $okAc    = ([regex]::Matches($textoAc, '(?im)^(?:psql:[^\r\n]*?:\s*)?NOTICE:\s+OK')).Count
    $notOkAc = ([regex]::Matches($textoAc, '(?im)^(?:psql:[^\r\n]*?:\s*)?ERROR')).Count
    $total   += $okAc
    $falhas  += $notOkAc

    if ($notOkAc -gt 0) {
        Write-Host "FALHOU: $notOkAc verificacao(oes) em $t" -ForegroundColor Red
    } else {
        Write-Host "OK: $okAc verificacao(oes) de drift em $t" -ForegroundColor Green
    }
}

# ----------------------------------------------------------------------------
# AUDITORIA ESTATICA DAS MIGRATIONS (REVOKE explicito)
# ----------------------------------------------------------------------------
# Nao toca no banco: varre os arquivos de migration e exige que TODO objeto
# criado receba, NA PROPRIA migration, REVOKE explicito de anon/
# authenticated (e de public, nas funcoes). Ver o cabecalho de
# supabase\tests\audita_migrations.py.
Write-Host ''
Write-Host '=== auditoria estatica das migrations ===' -ForegroundColor Cyan

$python = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $python) {
    Write-Host 'python nao encontrado -- pulando a auditoria estatica' -ForegroundColor Yellow
} else {
    $saidaAud = & $python (Join-Path $PSScriptRoot 'audita_migrations.py') 2>&1 |
                ForEach-Object { $_.ToString() }
    $saidaAud | ForEach-Object { Write-Host $_ }

    $codigoAud = $LASTEXITCODE
    $total++
    if ($codigoAud -ne 0) {
        $falhas++
        Write-Host 'FALHOU: auditoria estatica das migrations' -ForegroundColor Red
    } else {
        Write-Host 'OK: auditoria estatica das migrations' -ForegroundColor Green
    }
}

# ----------------------------------------------------------------------------
# VARREDURA DE ENCODING (UTF-8 sem BOM, sem mojibake)
# ----------------------------------------------------------------------------
# Nao toca no banco: confere que todo arquivo de texto do repositorio esta
# em UTF-8 valido, sem BOM, sem assinatura de dupla codificacao, e que os
# .ps1 sao ASCII puro (o PS 5.1 le .ps1 sem BOM como ANSI). Ver o
# cabecalho de supabase\tools\varre_encoding.py.
Write-Host ''
Write-Host '=== varredura de encoding ===' -ForegroundColor Cyan

if (-not $python) {
    Write-Host 'python nao encontrado - pulando a varredura de encoding' -ForegroundColor Yellow
} else {
    $saidaEnc = & $python (Join-Path $Raiz 'supabase\tools\varre_encoding.py') 2>&1 |
                ForEach-Object { $_.ToString() }
    $saidaEnc | ForEach-Object { Write-Host $_ }

    $codigoEnc = $LASTEXITCODE
    $total++
    if ($codigoEnc -ne 0) {
        $falhas++
        Write-Host 'FALHOU: varredura de encoding' -ForegroundColor Red
    } else {
        Write-Host 'OK: varredura de encoding' -ForegroundColor Green
    }
}

# ----------------------------------------------------------------------------
# TESTE DE PONTA A PONTA (API REST, tokens reais)
# ----------------------------------------------------------------------------
# Nao usa `set local role` nem GUCs simulados: faz login de verdade pela
# API de autenticacao do Supabase local e chama as funcoes e views pelo
# endpoint REST -- exatamente como o front faria.
Write-Host ''
Write-Host '=== e2e: API REST com token real ===' -ForegroundColor Cyan

if (-not $python) {
    Write-Host 'FALHOU: python nao encontrado - e2e REST NAO EXECUTADO' -ForegroundColor Red
    # "nao executado" = falha: um build verde sem e2e nao vale nada.
    $total++
    $falhas++
} else {
    $saidaE2e = & $python (Join-Path $PSScriptRoot 'e2e_rest.py') 2>&1
    $codigoE2e = $LASTEXITCODE
    $saidaE2e | ForEach-Object { Write-Host $_ }

    $textoE2e = ($saidaE2e | Out-String)
    $okE2e = ([regex]::Matches($textoE2e, '(?m)^\s*ok\s+\d+\.')).Count
    $notOkE2e = ([regex]::Matches($textoE2e, '(?m)^\s*NOT OK\s+\d+\.')).Count
    $total += $okE2e
    $falhas += $notOkE2e

    if ($codigoE2e -ne 0) {
        $falhas++
        Write-Host "FALHOU: e2e REST saiu com codigo $codigoE2e" -ForegroundColor Red
    }

    if ($notOkE2e -gt 0) {
        Write-Host "FALHOU: $notOkE2e verificacao(oes) no e2e" -ForegroundColor Red
    } elseif ($codigoE2e -eq 0) {
        Write-Host "OK: $okE2e verificacao(oes) no e2e" -ForegroundColor Green
    }
}

# ----------------------------------------------------------------------------
# TESTE DE STORAGE (Fase 1: achados A2 e A7) - API real do Storage
# ----------------------------------------------------------------------------
# Complementa o 09 (que testa a policy por SQL): aqui o comportamento e
# verificado pelo CAMINHO REAL do front - HTTP com token de verdade (upload,
# substituicao, download, listagem), incluindo o `anon`.
Write-Host ''
Write-Host '=== e2e: storage (API real) ===' -ForegroundColor Cyan

if (-not $python) {
    Write-Host 'FALHOU: python nao encontrado - e2e STORAGE NAO EXECUTADO' -ForegroundColor Red
    $total++
    $falhas++
} else {
    $saidaSt = & $python (Join-Path $PSScriptRoot 'e2e_storage_fase1.py') 2>&1
    $codigoSt = $LASTEXITCODE
    $saidaSt | ForEach-Object { Write-Host $_ }

    $textoSt = ($saidaSt | Out-String)
    $okSt    = ([regex]::Matches($textoSt, '(?m)^\s*ok\s+\d+\.')).Count
    $notOkSt = ([regex]::Matches($textoSt, '(?m)^\s*NOT OK\s+\d+\.')).Count
    $total += $okSt
    $falhas += $notOkSt

    if ($codigoSt -ne 0) {
        $falhas++
        Write-Host "FALHOU: e2e de storage saiu com codigo $codigoSt" -ForegroundColor Red
    }

    if ($notOkSt -gt 0) {
        Write-Host "FALHOU: $notOkSt verificacao(oes) no e2e de storage" -ForegroundColor Red
    } elseif ($codigoSt -eq 0) {
        Write-Host "OK: $okSt verificacao(oes) no e2e de storage" -ForegroundColor Green
    }
}

# ----------------------------------------------------------------------------
# TESTE DE STORAGE (Etapa F2) - bucket `documentos`
# ----------------------------------------------------------------------------
# O envio de documentos pelo app: auditor grava no proprio condominio, leitor
# nao grava nem cria URL assinada, alheio nao escreve, reenvio do mesmo caminho
# nao sobrescreve, anon nao ve nada.
Write-Host ''
Write-Host '=== e2e: storage documentos (API real) ===' -ForegroundColor Cyan

if (-not $python) {
    Write-Host 'FALHOU: python nao encontrado - e2e STORAGE DOCUMENTOS NAO EXECUTADO' -ForegroundColor Red
    $total++
    $falhas++
} else {
    $saidaDoc = & $python (Join-Path $PSScriptRoot 'e2e_storage_documentos.py') 2>&1
    $codigoDoc = $LASTEXITCODE
    $saidaDoc | ForEach-Object { Write-Host $_ }

    $textoDoc = ($saidaDoc | Out-String)
    $okDoc    = ([regex]::Matches($textoDoc, '(?m)^\s*ok\s+\d+\.')).Count
    $notOkDoc = ([regex]::Matches($textoDoc, '(?m)^\s*NOT OK\s+\d+\.')).Count
    $total += $okDoc
    $falhas += $notOkDoc

    if ($codigoDoc -ne 0) {
        $falhas++
        Write-Host "FALHOU: e2e de storage documentos saiu com codigo $codigoDoc" -ForegroundColor Red
    }

    if ($notOkDoc -gt 0) {
        Write-Host "FALHOU: $notOkDoc verificacao(oes) no e2e de storage documentos" -ForegroundColor Red
    } elseif ($codigoDoc -eq 0) {
        Write-Host "OK: $okDoc verificacao(oes) no e2e de storage documentos" -ForegroundColor Green
    }
}

# ----------------------------------------------------------------------------
# COBERTURA DE FUNCOES (apos a bateria, com track_functions = 'all')
# ----------------------------------------------------------------------------
# Protecao estrutural: toda funcao de producao do schema public precisa ter
# um caminho feliz E uma negacao exercitados de verdade. Foi o que expos as
# duas RPCs que nunca funcionaram (fn_aprovar_staging e
# fn_reconciliar_competencia) - a bateria passava sem exercitar o caminho
# feliz delas.
#
# O arquivo e autocontido e NAO depende de pgtap: usa NOTICE (OK) e
# EXCEPTION (falha), como o teste de drift.
Write-Host ''
Write-Host '=== cobertura de funcoes (08) ===' -ForegroundColor Cyan

$caminhoCobertura = Join-Path $PSScriptRoot '08_cobertura_funcoes.test.sql'
$saidaCob = Invoke-PsqlArquivo $caminhoCobertura -NaoFalhar
$saidaCob | ForEach-Object { Write-Host $_ }

$textoCob = ($saidaCob | Out-String)
# O prefixo "psql:<arquivo>:<linha>:" aparece quando o SQL roda com -f;
# o regex aceita os dois formatos.
$okCob    = ([regex]::Matches($textoCob, '(?im)^(?:psql:[^\r\n]*?:\s*)?NOTICE:\s+OK')).Count
$notOkCob = ([regex]::Matches($textoCob, '(?im)^(?:psql:[^\r\n]*?:\s*)?ERROR')).Count
$total   += $okCob
$falhas  += $notOkCob

if ($notOkCob -gt 0) {
    Write-Host "FALHOU: $notOkCob verificacao(oes) de cobertura de funcoes" -ForegroundColor Red
} else {
    Write-Host "OK: $okCob verificacao(oes) de cobertura de funcoes" -ForegroundColor Green
}

# ----------------------------------------------------------------------------
# IDEMPOTENCIA DAS MIGRATIONS NOVAS (reaplica e compara o estado)
# ----------------------------------------------------------------------------
# Reaplica as 3 migrations criadas na Etapa 7 e compara o snapshot do schema
# public (definicoes + grants) antes e depois. Se a reaplicacao mudar
# alguma coisa, a migration NAO era idempotente e o build quebra.
Write-Host ''
Write-Host '=== idempotencia das migrations novas ===' -ForegroundColor Cyan

$snapshotAntes = (Invoke-Psql $SqlSnapshot) -join "`n"

$idempotenteOk = $true
foreach ($m in $MigrationsIdempotentes) {
    $caminhoMig = Join-Path $Raiz ("supabase\migrations\" + $m)
    if (-not (Test-Path $caminhoMig)) {
        Write-Host "migration ausente: $m" -ForegroundColor Red
        $idempotenteOk = $false
        continue
    }

    # Envia o arquivo por docker cp (bytes integros): pelo pipe do PS 5.1 os
    # acentos viravam "?" e o snapshot compararia definicoes diferentes.
    $saidaMig = Invoke-PsqlArquivo $caminhoMig -NaoFalhar
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FALHOU ao reaplicar: $m" -ForegroundColor Red
        $saidaMig | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        $idempotenteOk = $false
    }
}

$snapshotDepois = (Invoke-Psql $SqlSnapshot) -join "`n"

$total++
if ($idempotenteOk -and ($snapshotAntes -eq $snapshotDepois)) {
    Write-Host 'OK: migrations reaplicadas sem mudar o estado (idempotentes)' -ForegroundColor Green
} else {
    $falhas++
    Write-Host 'FALHOU: reaplicacao mudou o estado (migration nao idempotente)' -ForegroundColor Red
    $antesL = $snapshotAntes -split "`n"
    $depoisL = $snapshotDepois -split "`n"
    Compare-Object $antesL $depoisL |
        Select-Object -First 20 |
        ForEach-Object { Write-Host ("  " + $_.SideIndicator + " " + $_.InputObject) -ForegroundColor Red }
}

# ----------------------------------------------------------------------------
# DESLIGA A INSTRUMENTACAO (track_functions volta ao padrao 'none')
# ----------------------------------------------------------------------------
Invoke-Psql "alter system set track_functions = 'none';
select pg_reload_conf();" -Usuario 'supabase_admin' -NaoFalhar | Out-Null

Write-Host ''
Write-Host '========================================' -ForegroundColor Cyan
Write-Host "Total de testes: $total" -ForegroundColor Cyan
if ($falhas -gt 0) {
    Write-Host "FALHAS: $falhas" -ForegroundColor Red
    Write-Host 'BUILD FALHOU' -ForegroundColor Red
    exit 1
}
Write-Host 'Todas as verificacoes de seguranca passaram.' -ForegroundColor Green
Write-Host 'BUILD OK' -ForegroundColor Green
exit 0
