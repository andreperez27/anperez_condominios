import Modal from '../ui/Modal.jsx'
import Badge from '../ui/Badge.jsx'

export default function MenuUsuario({ aberto, aoFechar, usuario, papeis, condominios, aoSair }) {
  return (
    <Modal aberto={aberto} titulo="Minha conta" aoFechar={aoFechar} largura={480}>
      <dl className="conta">
        <dt>E-mail</dt>
        <dd>{usuario?.email || '—'}</dd>
        <dt>Condominios</dt>
        <dd>
          {condominios?.length
            ? condominios.map((c) => c.nome || c.id).join(', ')
            : 'sem vinculo'}
        </dd>
        <dt>Papeis no condominio ativo</dt>
        <dd>
          {papeis?.length ? (
            <span className="conta__papeis">
              {papeis.map((p) => (
                <Badge key={p} variante="info">
                  {p}
                </Badge>
              ))}
            </span>
          ) : (
            '—'
          )}
        </dd>
      </dl>
      <button type="button" className="botao botao--secundario botao--medio" onClick={aoSair}>
        Sair da conta
      </button>
    </Modal>
  )
}
