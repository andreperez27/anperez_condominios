import Botao from './Botao.jsx'
import Icone from './Icone.jsx'

export function EstadoCarregando({ mensagem = 'Carregando...' }) {
  return (
    <div className="estado estado--carregando" role="status" aria-live="polite">
      <span className="estado__spinner" aria-hidden="true" />
      <p>{mensagem}</p>
    </div>
  )
}

export function EstadoVazio({ titulo = 'Nada por aqui', descricao, acao }) {
  return (
    <div className="estado estado--vazio">
      <Icone nome="vazio" tamanho={28} />
      <p className="estado__titulo">{titulo}</p>
      {descricao ? <p className="estado__descricao">{descricao}</p> : null}
      {acao ? <div className="estado__acao">{acao}</div> : null}
    </div>
  )
}

export function EstadoErro({ mensagem, aoTentarNovamente }) {
  return (
    <div className="estado estado--erro" role="alert">
      <Icone nome="alerta" tamanho={28} />
      <p className="estado__titulo">Nao foi possivel carregar os dados</p>
      <p className="estado__descricao">{mensagem}</p>
      {aoTentarNovamente ? (
        <div className="estado__acao">
          <Botao variante="secundario" onClick={aoTentarNovamente}>
            Tentar de novo
          </Botao>
        </div>
      ) : null}
    </div>
  )
}

export function AvisoPermissao({ mensagem = 'Voce nao tem permissao para esta operacao neste condominio.' }) {
  return (
    <div className="aviso aviso--permissao" role="alert">
      <Icone nome="alerta" tamanho={18} />
      <p>{mensagem}</p>
    </div>
  )
}

export function AvisoSuprimido({ mensagem = 'dado suprimido pelo limiar de privacidade' }) {
  return (
    <p className="aviso aviso--suprimido">
      <Icone nome="alerta" tamanho={14} /> {mensagem}
    </p>
  )
}

export function EstadoSucesso({ mensagem = 'Operacao concluida com sucesso' }) {
  return (
    <div className="estado estado--sucesso" role="status" aria-live="polite">
      <span className="estado__check" aria-hidden="true" />
      <p>{mensagem}</p>
    </div>
  )
}
