/* Icones SVG proprios (traço 1.5, 20x20, currentColor): sem fonte externa,
   sem CDN, sem pacote. */
const CAMINHOS = {
  painel: 'M3 10.5 10 3.5 10 10.5zM13 4h7v6h-7zM13 13h7v7h-7zM3 17h7v3H3z',
  financeiro: 'M3 17l5-5 3 3 6-7M17 8h4v4',
  controle: 'M12 3 L20 6 V12 C20 16.5 16.6 19.8 12 21 C7.4 19.8 4 12 4 6 Z M9 12 L11 14 L15 10',
  gestao: 'M4 20V9l6-4 6 4v11M9 20v-6h4v6',
  administracao: 'M12 3l7 3v5c0 4-3 7-7 8-4-1-7-4-7-8V6zM9.5 12l2 2 3.5-4',
  lancamentos: 'M4 6h16M4 12h16M4 18h10',
  condominio: 'M3 21h18M5 21V8l7-5 7 5v13M9 21v-6h6v6',
  usuario: 'M12 4a4 4 0 1 0 0 8a4 4 0 1 0 0-8zM4 21a8 8 0 0 1 16 0',
  alerta: 'M12 4l9 16H3zM12 10v4M12 17v.01',
  check: 'M4 12l5 5L20 6',
  fechar: 'M6 6l12 12M18 6L6 18',
  menu: 'M4 7h16M4 12h16M4 17h16',
  seta: 'M9 6l6 6-6 6',
  filtro: 'M3 5h18l-7 8v6l-4 2v-8z',
  download: 'M12 3v12M7 11l5 5 5-5M4 21h16',
  vazio: 'M4 8h16v12H4zM4 8l4-4h8l4 4',
  lupa: 'M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-4-4',
  anexar: 'M20 11.5 12 19.5a5 5 0 0 1-7-7l8.5-8.5a3.5 3.5 0 0 1 5 5L10 17.5a2 2 0 0 1-3-3l8-8',
}

export default function Icone({ nome, tamanho = 20, className = '', ...resto }) {
  const d = CAMINHOS[nome] || CAMINHOS.painel
  return (
    <svg
      width={tamanho}
      height={tamanho}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.5"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
      className={className}
      {...resto}
    >
      <path d={d} />
    </svg>
  )
}
