/* Regressao da ETAPA F2: o condominio inicial vem escolhido pelo CONTEXTO
   (e nao por uma tela especifica). Antes, so o Painel escolhia o primeiro
   condominio; quem abria direto em /controle/pendencias (ou recarregava nela)
   via "sem condominio ativo" e NENHUM botao aparecia. */
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'

vi.mock('../src/lib/supabaseClient.js', () => ({
  supabase: {
    auth: {
      getSession: async () => ({
        data: { session: { access_token: 'token', user: { id: 'user-1' } } },
      }),
      onAuthStateChange: () => ({
        data: { subscription: { unsubscribe: () => {} } },
      }),
    },
  },
}))

vi.mock('../src/lib/api.js', () => ({
  lerView: async (view) =>
    view === 'v_meus_condominios'
      ? [
          { condominio_id: 'cond-1', nome: 'Condomínio Um', cidade: 'Santo André', uf: 'SP' },
        ]
      : [],
  chamarRpc: async () => [],
  mensagemDeErro: (e) => e?.message || 'erro',
}))

import { SessaoContexto, useSessao } from '../src/context/SessaoContexto.jsx'

function Sonda() {
  const { condominioAtivo, condominios } = useSessao()
  return (
    <div>
      <p data-testid="lista">{condominios.length}</p>
      <p data-testid="ativo">{condominioAtivo || 'vazio'}</p>
    </div>
  )
}

describe('sessao — condominio inicial do contexto', () => {
  beforeEach(() => {
    vi.restoreAllMocks()
  })

  it('o contexto escolhe o primeiro condominio quando ha lista', async () => {
    render(
      <SessaoContexto>
        <Sonda />
      </SessaoContexto>,
    )
    await waitFor(() => expect(screen.getByTestId('lista')).toHaveTextContent('1'))
    await waitFor(() =>
      expect(screen.getByTestId('ativo')).toHaveTextContent('cond-1'),
    )
  })
})
