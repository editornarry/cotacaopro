// ─────────────────────────────────────────────────
// js/cotacao.js — Lógica de cotação
// ─────────────────────────────────────────────────

const Cotacao = (() => {

  // Cache local de tabelas para não buscar toda hora
  let _cache = null;
  let _cacheTempo = 0;
  const CACHE_TTL = 5 * 60 * 1000; // 5 minutos

  // ── Carrega estrutura completa do banco ──
  async function carregarTabelas() {
    const agora = Date.now();
    if (_cache && (agora - _cacheTempo) < CACHE_TTL) return _cache;

    const [
      { data: operadoras },
      { data: tipos },
      { data: planos },
      { data: precos }
    ] = await Promise.all([
      db.from('operadoras').select('*').eq('ativo', true).order('ordem'),
      db.from('tipos_contrato').select('*').eq('ativo', true).order('ordem'),
      db.from('planos').select('*').eq('ativo', true).order('ordem'),
      db.from('tabela_precos').select('*').eq('ativo', true)
    ]);

    _cache = { operadoras, tipos, planos, precos };
    _cacheTempo = agora;
    return _cache;
  }

  function invalidarCache() { _cache = null; }

  // ── Retorna tipos de contrato por operadora ──
  function getTiposPorOperadora(tabelas, operadoraId) {
    return tabelas.tipos.filter(t => t.operadora_id === operadoraId);
  }

  // ── Retorna planos por tipo ──
  function getPlanosPorTipo(tabelas, tipoId) {
    return tabelas.planos.filter(p => p.tipo_contrato_id === tipoId);
  }

  // ── Busca preço específico ──
  function getPreco(tabelas, planoId, copart, faixa, cobertura) {
    return tabelas.precos.find(p =>
      p.plano_id === planoId &&
      p.copart   === copart &&
      p.faixa    === faixa &&
      p.cobertura === cobertura
    ) || null;
  }

  // ── Calcula valor com desconto ──
  function calcularValorDesc(preco) {
    if (!preco) return null;
    return preco.valor_desc !== null && preco.valor_desc !== undefined
      ? Number(preco.valor_desc)
      : Number(preco.valor) * 0.85;
  }

  // ── Processa uma cotação completa ──
  // Suporta múltiplas coparticipações no mesmo PDF
  function processar(tabelas, { planoId, coparts, idades, coberturas }) {
    const resultado = {
      itens: [],     // por beneficiário
      totais: {},    // { PARCIAL: { enf, apt, amb }, TOTAL: {...} }
      erros: []
    };

    coparts.forEach(copart => resultado.totais[copart] = { amb: 0, enf: 0, apt: 0 });

    idades.forEach((idadeStr, idx) => {
      const idade = parseInt(idadeStr);
      if (isNaN(idade) || idade < 0 || idade > 120) {
        resultado.erros.push(`Idade inválida: ${idadeStr}`);
        return;
      }

      const faixaInfo = getFaixa(idade);
      const benefItem = {
        idx: idx + 1,
        idade,
        faixa: faixaInfo.t,
        coparts: {}
      };

      coparts.forEach(copart => {
        const linhas = [];

        coberturas.forEach(cob => {
          const preco = getPreco(tabelas, planoId, copart, faixaInfo.k, cob);
          if (!preco) return;

          const vDesc  = calcularValorDesc(preco);
          const vNormal = Number(preco.valor);
          linhas.push({ cobertura: cob, vDesc, vNormal });
          resultado.totais[copart][cob] = (resultado.totais[copart][cob] || 0) + vDesc;
        });

        benefItem.coparts[copart] = linhas;
      });

      if (Object.values(benefItem.coparts).some(l => l.length > 0)) {
        resultado.itens.push(benefItem);
      }
    });

    return resultado;
  }

  // ── Salva cotação no banco ──
  async function salvar(userId, meta, resultado) {
    const totP = resultado.totais['PARCIAL'] || {};
    const totT = resultado.totais['TOTAL']   || {};

    const { data, error } = await db.from('cotacoes').insert({
      user_id:   userId,
      operadora: meta.operadoraNome,
      tipo:      meta.tipoNome,
      plano:     meta.planoNome,
      cliente:   meta.cliente || '',
      vidas:     resultado.itens.length,
      total_enf: (totP.enf || 0) + (totT.enf || 0),
      total_apt: (totP.apt || 0) + (totT.apt || 0),
      total_amb: (totP.amb || 0) + (totT.amb || 0),
      payload:   { meta, resultado }
    }).select().single();

    if (error) console.error('Erro ao salvar cotação:', error);
    return data;
  }

  // ── Busca histórico do usuário ──
  async function getHistorico(userId, limite = 50) {
    const { data } = await db
      .from('cotacoes')
      .select('*')
      .eq('user_id', userId)
      .order('criado_em', { ascending: false })
      .limit(limite);
    return data || [];
  }

  // ── Busca rede de atendimento ──
  async function getRedeAtendimento(operadoraId, cidade = 'Manaus') {
    const { data } = await db
      .from('rede_atendimento')
      .select('*')
      .eq('operadora_id', operadoraId)
      .eq('cidade', cidade)
      .eq('ativo', true)
      .order('tipo')
      .order('ordem');
    return data || [];
  }

  return {
    carregarTabelas,
    invalidarCache,
    getTiposPorOperadora,
    getPlanosPorTipo,
    getPreco,
    processar,
    salvar,
    getHistorico,
    getRedeAtendimento
  };
})();
