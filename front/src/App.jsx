import { Suspense, lazy, useEffect } from 'react'
import { Navigate, Route, Routes } from 'react-router-dom'
import Layout from './components/layout/Layout.jsx'
import Login from './pages/Login.jsx'
import SemVinculo from './pages/SemVinculo.jsx'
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

/* Rotas:
   /login                          → publica
   /sem-vinculo                    → publica (logado, sem papel)
   /                               → painel (exige sessao)
   /controle/conciliacao           → modulo pronto
   /<modulo>/<id>                  → modulo em desenvolvimento
*/
export default function App() {
  const { sessao, carregando, listaCarregada, condominios, erro } = useSessao()

  // Enquanto a lista de condominios NAO terminou, a interface NAO pode
  // concluir "sem vinculo" (seria mentir sobre o estado da carga).
  if (carregando || (sessao && !listaCarregada)) {
    return (
      <div className="app__carregando">
        <EstadoCarregando mensagem="Verificando sua sessao..." />
      </div>
    )
  }

  // Erro de carga (rede, banco, view fora do ar) NAO e a mesma coisa que
  // "conta sem vinculo": mostrar "sem vinculo" esconderia a falha real.
  if (sessao && erro) {
    return (
      <div className="app__carregando">
        <EstadoErro mensagem={erro.message || erro} />
      </div>
    )
  }

  return (
    <Routes>
      <Route path="/login" element={sessao ? <Navigate to="/" replace /> : <Login />} />
      <Route
        path="/sem-vinculo"
        element={!sessao ? <Navigate to="/login" replace /> : <SemVinculo />}
      />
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
        <Route path=":grupo/:moduloId" element={<ModuloEmDesenvolvimento />} />
        <Route path="*" element={<ModuloEmDesenvolvimento />} />
      </Route>
    </Routes>
  )
}

function Painel() {
  const {
    condominios,
    condominioAtivo,
    setCondominioAtivo,
    competencias,
    competenciaAtiva,
    setCompetenciaAtiva,
  } = useSessao()

  // Primeiro acesso: escolhe o primeiro condominio (o banco e a autoridade
  // sobre a lista; o front apenas escolhe o inicial). A escolha acontece
  // em um efeito — mudar estado DURANTE o render de outro componente
  // dispara o erro do React ("cannot update a component while rendering").
  useEffect(() => {
    if (!condominioAtivo && condominios.length > 0) {
      setCondominioAtivo(condominios[0].id)
    }
  }, [condominioAtivo, condominios, setCondominioAtivo])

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
