import { describe, it, expect } from 'vitest'
import { spawnSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { validarConfiguracao } from '../scripts/validar-producao.js'

/* Valores SINTETICOS: nenhum dado ou credencial de producao aparece aqui. */
const URL_VALIDA = 'https://abcdefghijklmnopqrst.supabase.co'
const CHAVE_NOVA = `sb_publishable_${'A'.repeat(31)}`

function emBase64Url(objeto) {
  return Buffer.from(JSON.stringify(objeto), 'utf8').toString('base64url')
}

function jwt(role, alg = 'HS256') {
  const cabecalho = emBase64Url({ alg, typ: 'JWT' })
  const payload = emBase64Url({ iss: 'supabase', role, exp: 4102444800 })
  return `${cabecalho}.${payload}.${'a'.repeat(24)}`
}

const CHAVE_JWT_ANON = jwt('anon')
const CHAVE_JWT_ADMIN = jwt('service_role')

function ambiente(sobrescrever = {}) {
  return {
    VITE_SUPABASE_URL: URL_VALIDA,
    VITE_SUPABASE_ANON_KEY: CHAVE_NOVA,
    ...sobrescrever,
  }
}

function mensagens(resultado) {
  return resultado.erros.join(' | ')
}

// O Vitest roda com a raiz em front/ (vide vite.config.js).
const raizFront = process.cwd()
const scriptCli = join(raizFront, 'scripts', 'validar-producao.js')
const arquivoWorkflow = join(
  raizFront,
  '..',
  '.github',
  'workflows',
  'publicar.yml',
)

function ambienteLimpo(extras = {}) {
  const base = { ...process.env }
  delete base.VITE_SUPABASE_URL
  delete base.VITE_SUPABASE_ANON_KEY
  return { ...base, ...extras }
}

function executarCli(extras = {}) {
  return spawnSync(process.execPath, [scriptCli], {
    env: ambienteLimpo(extras),
    encoding: 'utf8',
  })
}

describe('validacao de producao', () => {
  it('aprova URL HTTPS e chave publica no formato novo', () => {
    const resultado = validarConfiguracao(ambiente())
    expect(resultado.ok).toBe(true)
    expect(resultado.erros).toHaveLength(0)
    expect(resultado.projeto).toBe('abcdefghijklmnopqrst')
  })

  it('aprova JWT legado com role anon, typ JWT e alg HS256', () => {
    const resultado = validarConfiguracao(
      ambiente({ VITE_SUPABASE_ANON_KEY: CHAVE_JWT_ANON }),
    )
    expect(resultado.ok).toBe(true)
  })

  it('rejeita URL ausente', () => {
    const resultado = validarConfiguracao({ VITE_SUPABASE_ANON_KEY: CHAVE_NOVA })
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('VITE_SUPABASE_URL: ausente')
  })

  it('rejeita chave ausente', () => {
    const resultado = validarConfiguracao({ VITE_SUPABASE_URL: URL_VALIDA })
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('VITE_SUPABASE_ANON_KEY: ausente')
  })

  it('rejeita URL vazia', () => {
    const resultado = validarConfiguracao(ambiente({ VITE_SUPABASE_URL: '   ' }))
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('VITE_SUPABASE_URL: vazia')
  })

  it('rejeita chave vazia', () => {
    const resultado = validarConfiguracao(
      ambiente({ VITE_SUPABASE_ANON_KEY: '\t  \n' }),
    )
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('VITE_SUPABASE_ANON_KEY: vazia')
  })

  it('rejeita URL HTTP', () => {
    const resultado = validarConfiguracao(
      ambiente({
        VITE_SUPABASE_URL: 'http://abcdefghijklmnopqrst.supabase.co',
      }),
    )
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('protocolo deve ser HTTPS')
  })

  it('rejeita URL invalida', () => {
    const resultado = validarConfiguracao(
      ambiente({ VITE_SUPABASE_URL: 'nao-e-uma-url' }),
    )
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('URL invalida')
  })

  it('rejeita host que nao e um projeto Supabase', () => {
    const resultado = validarConfiguracao(
      ambiente({
        VITE_SUPABASE_URL: 'https://abcdefghijklmnopqrst.supabase.co.evil.example',
      }),
    )
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('host inesperado')
  })

  it('rejeita URL com caminho, credenciais ou query', () => {
    const bases = [
      'https://abcdefghijklmnopqrst.supabase.co/rest/v1',
      'https://usuario:senha@abcdefghijklmnopqrst.supabase.co',
      'https://abcdefghijklmnopqrst.supabase.co?x=1',
    ]
    for (const url of bases) {
      const resultado = validarConfiguracao(ambiente({ VITE_SUPABASE_URL: url }))
      expect(resultado.ok).toBe(false)
    }
  })

  it('rejeita chave administrativa sb_secret_', () => {
    const resultado = validarConfiguracao(
      ambiente({ VITE_SUPABASE_ANON_KEY: `sb_secret_${'B'.repeat(31)}` }),
    )
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('administrativa sb_secret_')
  })

  it('rejeita JWT com role service_role', () => {
    const resultado = validarConfiguracao(
      ambiente({ VITE_SUPABASE_ANON_KEY: CHAVE_JWT_ADMIN }),
    )
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).toContain('role administrativo')
  })

  it('rejeita chave temporaria e chave arbitraria', () => {
    for (const chave of [`sb_temp_${'C'.repeat(31)}`, 'chave_qualquer_123']) {
      const resultado = validarConfiguracao(
        ambiente({ VITE_SUPABASE_ANON_KEY: chave }),
      )
      expect(resultado.ok).toBe(false)
    }
  })

  it('as mensagens de erro nao revelam valores', () => {
    const segredo = 'SENTINELA_NAO_REVELAR_987654'
    const resultado = validarConfiguracao(
      ambiente({ VITE_SUPABASE_ANON_KEY: segredo }),
    )
    expect(resultado.ok).toBe(false)
    expect(mensagens(resultado)).not.toContain(segredo)
    expect(mensagens(resultado)).not.toContain('SENTINELA')
  })

  it('o CLI falha com codigo diferente de zero e nao imprime valores', () => {
    const segredo = 'SENTINELA_CLI_NAO_REVELAR_123'
    const saida = executarCli({
      VITE_SUPABASE_URL: URL_VALIDA,
      VITE_SUPABASE_ANON_KEY: segredo,
    })
    expect(saida.status).not.toBe(0)
    const combinado = `${saida.stdout}${saida.stderr}`
    expect(combinado).not.toContain(segredo)
    expect(combinado).not.toContain('SENTINELA_CLI')
    expect(combinado).toContain('VITE_SUPABASE_ANON_KEY')
  })

  it('o CLI aprova uma configuracao sintetica valida', () => {
    const saida = executarCli({
      VITE_SUPABASE_URL: URL_VALIDA,
      VITE_SUPABASE_ANON_KEY: CHAVE_NOVA,
    })
    expect(saida.status).toBe(0)
    expect(`${saida.stdout}${saida.stderr}`).toContain('OK')
  })

  it('o workflow valida antes de construir o artefato', () => {
    const fluxo = readFileSync(arquivoWorkflow, 'utf8')
    const inicio = fluxo.indexOf('- name: Validar configuracao de producao')
    const validacao = fluxo.indexOf('npm run check:producao', inicio)
    const build = fluxo.indexOf('npm run build')

    expect(inicio).toBeGreaterThan(-1)
    expect(validacao).toBeGreaterThan(-1)
    expect(build).toBeGreaterThan(-1)
    expect(validacao).toBeLessThan(build)

    const bloco = fluxo.slice(inicio, validacao)
    expect(bloco).toContain('VITE_SUPABASE_URL: ${{ vars.VITE_SUPABASE_URL }}')
    expect(bloco).toContain(
      'VITE_SUPABASE_ANON_KEY: ${{ secrets.VITE_SUPABASE_ANON_KEY }}',
    )
  })
})
