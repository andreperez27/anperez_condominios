import { Suspense, lazy } from 'react'
import { Navigate, Route, Routes, useLocation } from 'react-router-dom'
import Layout from './components/layout/Layout.jsx'
import Login from './pages/Login.jsx'
import SemVinculo from './pages/SemVinculo.jsx'
import CallbackAuth from './pages/CallbackAuth.jsx'
import RedefinirSenha from './pages/RedefinirSenha.jsx'
import { ROTAS_DE_LINK_AUTH } from './lib/rotas.js'
import ModuloEmDesenvolvimento from './pages/ModuloEmDesenvolvimento.jsx'
import { useSessao } from './context/SessaoContexto.jsx'
import { EstadoCarregando, EstadoErro } from './components/ui/Estados.jsx'

/* Divisao de codigo por rota (Fase 1.3D, Etapa G): cada modulo so e' baixado
   quando e' aberto. O `supabase-js` continua no chunk principal porque a
   sessao precisa dele desde o primeiro carregamento. */
const Dashboard = lazy(() => import('./features/painel/Dashboard.jsx'))
const Conciliacao = lazy(() => import('./features/conciliacao/Conciliacao.jsx'))
const PendenciasCobertura = lazy(
  () => import('./features/pendencias/PendenciasCobertura.jsx'),
)
const ContasMapeadas = lazy(
  () => import('./features/contas/ContasMapeadas.jsx'),
)
const ExtratoTela = lazy(() => import('./features/extrato/ExtratoTela.jsx'))

/* Rotas:
   /login                          → publica
   /sem-vinculo                    → publica (logado, sem papel)
   /auth/callback                  → publica (troca codigo/token por sessao)
   /redefinir-senha                → publica (convite e recuperacao)
   /                               → painel (exige sessao)
   /controle/conciliacao           → modulo pronto
   /<modulo>/<id>                  → modulo em desenvolvimento
*/
export default function App() {
  const { sessao, carregando, listaCarregada, condominios, erro } = useSessao()
  const { pathname } = useLocation()

  // O retorno do e-mail CRIA a sessao: se o gate de carregamento cobrisse
  // essas rotas, o componente seria desmontado no meio da troca de codigo e
  // o link pareceria invalido. As duas telas tratam o proprio estado de
  // carregamento.
  const rotaDeLink = ROTAS_DE_LINK_AUTH.includes(pathname)

  // Enquanto a lista de condominios NAO terminou, a interface NAO pode
  // concluir "sem vinculo" (seria mentir sobre o estado da carga).
  if (!rotaDeLink && (carregando || (sessao && !listaCarregada))) {
    return (
      <div className="app__carregando">
        <EstadoCarregando mensagem="Verificando sua sessao..." />
      </div>
    )
  }

  // Erro de carga (rede, banco, view fora do ar) NAO e a mesma coisa que
  // "conta sem vinculo": mostrar "sem vinculo" esconderia a falha real.
  if (!rotaDeLink && sessao && erro) {
    return (
      <div className="app__carregando">
        <EstadoErro mensagem={erro.message || erro} />
      </div>
    )
  }

  return (
    <>
      <Routes>
      <Route path="/login" element={sessao ? <Navigate to="/" replace /> : <Login />} />
      <Route
        path="/sem-vinculo"
        element={!sessao ? <Navigate to="/login" replace /> : <SemVinculo />}
      />
      <Route path="/auth/callback" element={<CallbackAuth />} />
      <Route path="/redefinir-senha" element={<RedefinirSenha />} />
      <Route
        path="/"
        element={
          !sessao ? (
            <Navigate to="/login" replace />
          ) : condominios.length === 0 ? (
            <Navigate to="/sem-vinculo" replace />
          ) : (
            <Layout />
          )
        }
      >
        <Route
          index
          element={
            <Suspense fallback={<EstadoCarregando mensagem="Carregando o painel..." />}>
              <Painel />
            </Suspense>
          }
        />
        <Route path="extrato" element={<Navigate to="/extrato/consolidado" replace />} />
        <Route
          path="extrato/consolidado"
          element={
            <Suspense fallback={<EstadoCarregando mensagem="Carregando o extrato..." />}>
              <TelaExtrato tela="consolidado" />
            </Suspense>
          }
        />
        <Route
          path="extrato/analitico"
          element={
            <Suspense fallback={<EstadoCarregando mensagem="Carregando o extrato..." />}>
              <TelaExtrato tela="analitico" />
            </Suspense>
          }
        />
        <Route
          path="extrato/classificacao"
          element={
            <Suspense fallback={<EstadoCarregando mensagem="Carregando a classificacao..." />}>
              <TelaExtrato tela="classificacao" />
            </Suspense>
          }
        />
        <Route
          path="controle/conciliacao"
          element={
            <Suspense fallback={<EstadoCarregando mensagem="Carregando a conciliacao..." />}>
              <TelaConciliacao />
            </Suspense>
          }
        />
        <Route
          path="controle/pendencias"
          element={
            <Suspense fallback={<EstadoCarregando mensagem="Carregando a cobertura..." />}>
              <TelaPendencias />
            </Suspense>
          }
        />
        <Route
          path="controle/contas-mapeadas"
          element={
            <Suspense fallback={<EstadoCarregando mensagem="Carregando contas mapeadas..." />}>
              <TelaContasMapeadas />
            </Suspense>
          }
        />
        <Route path=":grupo/:moduloId" element={<ModuloEmDesenvolvimento />} />
        <Route path="*" element={<ModuloEmDesenvolvimento />} />
      </Route>
      </Routes>
    </>
  )
}

function Painel() {
  const {
    condominios,
    condominioAtivo,
    competencias,
    competenciaAtiva,
    setCompetenciaAtiva,
  } = useSessao()

  // O condominio inicial ja vem escolhido pelo contexto (SessaoContexto) —
  // nenhuma rota precisa refazer essa escolha.
  const condominio = condominios.find((c) => c.id === condominioAtivo) || null
  const competencia = competencias.find((c) => c.id === competenciaAtiva) || null
  return (
    <Dashboard
      condominioId={condominioAtivo}
      condominio={condominio}
      competencia={competencia}
      competencias={competencias}
      aoMudarCompetencia={setCompetenciaAtiva}
    />
  )
}

/* A tela de conciliacao usa o MESMO condominio e a MESMA competencia do
   painel (o contexto e' a unica fonte) — trocar de tela nao perde a
   selecao. */
function TelaConciliacao() {
  const {
    condominios,
    condominioAtivo,
    competencias,
    competenciaAtiva,
    setCompetenciaAtiva,
  } = useSessao()
  const condominio = condominios.find((c) => c.id === condominioAtivo) || null
  const competencia = competencias.find((c) => c.id === competenciaAtiva) || null
  return (
    <Conciliacao
      condominioId={condominioAtivo}
      condominio={condominio}
      competencia={competencia}
      competencias={competencias}
      aoMudarCompetencia={setCompetenciaAtiva}
    />
  )
}

/* A tela de Pendencias e cobertura usa o mesmo condominio do painel (o
   contexto e' a unica fonte). A competencia e' a do contexto: a cobertura
   mostra TODOS os meses que tem documento. */
function TelaPendencias() {
  const {
    condominios,
    condominioAtivo,
    competencias,
    competenciaAtiva,
    setCompetenciaAtiva,
  } = useSessao()
  const condominio = condominios.find((c) => c.id === condominioAtivo) || null
  return (
    <PendenciasCobertura
      condominioId={condominioAtivo}
      condominio={condominio}
      competencias={competencias}
      competenciaAtiva={competenciaAtiva}
      aoMudarCompetencia={setCompetenciaAtiva}
    />
  )
}

/* A tela de contas mapeadas usa o mesmo condominio do painel e os papeis
   da sessao. O banco permanece responsavel pela autorizacao das RPCs. */
function TelaContasMapeadas() {
  const { condominioAtivo, papeis = [] } = useSessao()
  return <ContasMapeadas condominioId={condominioAtivo} papeis={papeis} />
}

/* As tres telas do Extrato compartilham condominio e competencia do
   contexto — trocar de tela nao perde a selecao. */
function TelaExtrato({ tela }) {
  const {
    condominios,
    condominioAtivo,
    competencias,
    competenciaAtiva,
    setCompetenciaAtiva,
  } = useSessao()
  const condominio = condominios.find((c) => c.id === condominioAtivo) || null
  const competencia = competencias.find((c) => c.id === competenciaAtiva) || null
  return (
    <ExtratoTela
      tela={tela}
      condominioId={condominioAtivo}
      condominio={condominio}
      competencia={competencia}
      competencias={competencias}
      aoMudarCompetencia={setCompetenciaAtiva}
    />
  )
}
