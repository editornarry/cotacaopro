// ─────────────────────────────────────────────────
// js/pdf.js — Gerador de PDF visual
// ─────────────────────────────────────────────────

const PDF = (() => {

  const LABELS_COB = { amb: '🏥 Ambulatorial', enf: '🛏 Enfermaria', apt: '🌟 Apartamento' };
  const LABELS_TIPO = { hospital: '🏥 Hospital', hapClinica: '🩺 HapClínica', prontoAtendimento: '🚑 Pronto Atendimento', laboratorio: '🧪 Laboratório' };

  function gerarHTML({ meta, resultado, perfil, rede }) {
    const hoje = new Date().toLocaleDateString('pt-BR');
    const { operadoraNome, tipoNome, planoNome, cliente, corNome } = meta;
    const coparts = Object.keys(resultado.totais);
    const mostraAmbas = coparts.length > 1;

    // ── Header ──
    const headerHTML = `
      <div style="background:linear-gradient(135deg,#003d7a 0%,#0054a6 50%,#0077cc 100%);border-radius:16px;padding:28px 24px;margin-bottom:18px;color:white;box-shadow:0 8px 32px rgba(0,60,130,0.35);">
        <div style="display:flex;justify-content:space-between;align-items:flex-start;flex-wrap:wrap;gap:14px;">
          <div>
            <div style="font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase;opacity:0.7;margin-bottom:6px;">Cotação de Plano de Saúde</div>
            <div style="font-size:28px;font-weight:900;letter-spacing:-0.5px;line-height:1;">💊 ${operadoraNome}</div>
          </div>
          <div style="text-align:right;background:rgba(255,255,255,0.12);border-radius:12px;padding:10px 16px;backdrop-filter:blur(10px);">
            <div style="font-size:11px;font-weight:600;opacity:0.8;margin-bottom:3px;">📅 ${hoje}</div>
            <div style="font-size:11px;font-weight:600;opacity:0.8;">👥 ${resultado.itens.length} vida${resultado.itens.length !== 1 ? 's' : ''}</div>
          </div>
        </div>
        <div style="display:flex;gap:0;margin-top:18px;background:rgba(0,0,0,0.18);border-radius:10px;overflow:hidden;flex-wrap:wrap;">
          <div style="flex:1;min-width:110px;padding:10px 16px;border-right:1px solid rgba(255,255,255,0.12);">
            <div style="font-size:9px;font-weight:800;opacity:0.65;text-transform:uppercase;letter-spacing:0.8px;margin-bottom:3px;">Tipo</div>
            <div style="font-size:12.5px;font-weight:800;">${tipoNome}</div>
          </div>
          <div style="flex:1;min-width:110px;padding:10px 16px;border-right:1px solid rgba(255,255,255,0.12);">
            <div style="font-size:9px;font-weight:800;opacity:0.65;text-transform:uppercase;letter-spacing:0.8px;margin-bottom:3px;">Plano</div>
            <div style="font-size:12.5px;font-weight:800;">${planoNome}</div>
          </div>
          <div style="flex:1;min-width:110px;padding:10px 16px;">
            <div style="font-size:9px;font-weight:800;opacity:0.65;text-transform:uppercase;letter-spacing:0.8px;margin-bottom:3px;">Coparticipação</div>
            <div style="font-size:12.5px;font-weight:800;">${mostraAmbas ? 'Parcial + Total' : coparts[0]}</div>
          </div>
        </div>
      </div>`;

    // ── Cliente ──
    const clienteHTML = cliente ? `
      <div style="background:#eff6ff;border:1.5px solid #bfdbfe;border-radius:12px;padding:12px 16px;margin-bottom:14px;">
        <div style="font-size:9.5px;font-weight:800;color:#1d4ed8;text-transform:uppercase;letter-spacing:0.7px;margin-bottom:3px;">Cliente</div>
        <div style="font-size:15px;font-weight:800;color:#0f172a;">${cliente}</div>
      </div>` : '';

    // ── Corretor ──
    const corretorHTML = (perfil?.nome || perfil?.telefone) ? `
      <div style="background:#f8fafc;border:1.5px solid #e2e8f0;border-radius:12px;padding:12px 16px;margin-bottom:14px;display:flex;align-items:center;gap:14px;">
        <div style="background:linear-gradient(135deg,#003d7a,#0077cc);border-radius:50%;width:40px;height:40px;display:flex;align-items:center;justify-content:center;flex-shrink:0;color:white;font-size:18px;">👔</div>
        <div>
          <div style="font-size:9.5px;font-weight:800;color:#64748b;text-transform:uppercase;letter-spacing:0.7px;margin-bottom:3px;">Corretor Responsável</div>
          ${perfil.nome  ? `<div style="font-size:14px;font-weight:800;color:#0f172a;">${perfil.nome}</div>` : ''}
          ${perfil.telefone ? `<div style="font-size:12px;font-weight:600;color:#475569;margin-top:2px;">📞 ${perfil.telefone}</div>` : ''}
          ${perfil.susep ? `<div style="font-size:11px;color:#94a3b8;margin-top:1px;">SUSEP: ${perfil.susep}</div>` : ''}
        </div>
      </div>` : '';

    // ── Aviso desconto ──
    const avisoHTML = `
      <div style="background:#fffbeb;border-left:4px solid #f59e0b;border-radius:0 10px 10px 0;padding:10px 14px;margin-bottom:18px;font-size:12px;color:#1e293b;">
        <strong style="color:#92400e;">⭐ Desconto promocional:</strong> Valores promocionais válidos pelos <strong>3 primeiros meses</strong>. Após esse período aplica-se o valor normal da tabela.
      </div>`;

    // ── Beneficiários ──
    const benefHTML = resultado.itens.map((b, idx) => {
      const copartsTabs = mostraAmbas ? ['PARCIAL', 'TOTAL'] : coparts;

      const tabelasHTML = copartsTabs.map(cp => {
        const linhas = b.coparts[cp] || [];
        if (!linhas.length) return '';
        return `
          ${mostraAmbas ? `<div style="background:#f1f5f9;padding:6px 12px;font-size:10px;font-weight:800;text-transform:uppercase;letter-spacing:0.8px;color:#475569;border-top:1px solid #e2e8f0;">${cp === 'PARCIAL' ? 'Com Coparticipação' : 'Sem Coparticipação'}</div>` : ''}
          <table style="width:100%;border-collapse:collapse;background:white;">
            <thead>
              <tr style="background:#f8fafc;">
                <th style="padding:6px 12px;font-size:9.5px;text-align:left;color:#64748b;font-weight:700;text-transform:uppercase;letter-spacing:0.5px;">Cobertura</th>
                <th style="padding:6px 12px;font-size:9.5px;text-align:right;color:#64748b;font-weight:700;text-transform:uppercase;letter-spacing:0.5px;">Promo (3 meses)</th>
                <th style="padding:6px 12px;font-size:9.5px;text-align:right;color:#64748b;font-weight:700;text-transform:uppercase;letter-spacing:0.5px;">Após 3 meses</th>
              </tr>
            </thead>
            <tbody>
              ${linhas.map(l => `
                <tr>
                  <td style="padding:9px 12px;font-size:12.5px;color:#1e293b;font-weight:500;border-top:1px solid #f1f5f9;">${LABELS_COB[l.cobertura] || l.cobertura}</td>
                  <td style="padding:9px 12px;text-align:right;border-top:1px solid #f1f5f9;">
                    <div style="color:#0054a6;font-weight:800;font-size:13.5px;">${fmt(l.vDesc)}</div>
                    <div style="color:#94a3b8;font-size:10px;margin-top:1px;">com desconto</div>
                  </td>
                  <td style="padding:9px 12px;text-align:right;border-top:1px solid #f1f5f9;">
                    <div style="color:#475569;font-weight:600;font-size:12.5px;">${fmt(l.vNormal)}</div>
                  </td>
                </tr>`).join('')}
            </tbody>
          </table>`;
      }).join('');

      return `
        <div style="margin-bottom:14px;border:1.5px solid #e2e8f0;border-radius:14px;overflow:hidden;box-shadow:0 2px 8px rgba(0,60,130,0.06);">
          <div style="background:linear-gradient(90deg,#003d7a,#0054a6);padding:11px 16px;display:flex;align-items:center;gap:10px;">
            <div style="background:rgba(255,255,255,0.2);color:white;font-size:11px;font-weight:800;width:24px;height:24px;border-radius:50%;display:flex;align-items:center;justify-content:center;">${b.idx}</div>
            <span style="font-size:14px;font-weight:800;color:white;">Beneficiário — ${b.idade} anos</span>
            <span style="font-size:11px;color:rgba(255,255,255,0.65);margin-left:4px;">faixa ${b.faixa} anos</span>
          </div>
          ${tabelasHTML}
        </div>`;
    }).join('');

    // ── Resumo ──
    const resumoRows = coparts.map(cp => {
      const t = resultado.totais[cp] || {};
      const linhas = Object.entries(t)
        .filter(([, v]) => v > 0)
        .map(([cob, v]) => `
          <tr>
            <td style="padding:10px 16px;font-size:13px;color:#1e293b;font-weight:600;">
              ${mostraAmbas ? `<span style="font-size:10px;font-weight:700;text-transform:uppercase;color:#64748b;display:block;margin-bottom:1px;">${cp === 'PARCIAL' ? 'Com Copart.' : 'Sem Copart.'}</span>` : ''}
              ${LABELS_COB[cob] || cob}
            </td>
            <td style="padding:10px 16px;font-size:16px;font-weight:900;text-align:right;color:#0054a6;">${fmt(v)}</td>
          </tr>`).join('');
      return linhas;
    }).join('<tr><td colspan="2" style="padding:0;height:1px;background:#e2e8f0;"></td></tr>');

    const resumoHTML = `
      <div style="border:2px solid #0054a6;border-radius:14px;overflow:hidden;margin-top:10px;box-shadow:0 4px 16px rgba(0,84,166,0.12);">
        <div style="background:linear-gradient(90deg,#003d7a,#0054a6);padding:13px 16px;display:flex;align-items:center;gap:10px;">
          <span style="font-size:16px;">📊</span>
          <span style="color:white;font-weight:900;font-size:13px;text-transform:uppercase;letter-spacing:0.7px;">Resumo — ${resultado.itens.length} vida${resultado.itens.length !== 1 ? 's' : ''}</span>
        </div>
        <table style="width:100%;border-collapse:collapse;background:white;">
          <tbody>${resumoRows}</tbody>
        </table>
      </div>`;

    // ── Rede de atendimento ──
    let redeHTML = '';
    if (rede && rede.length > 0) {
      const grupos = {};
      rede.forEach(u => {
        if (!grupos[u.tipo]) grupos[u.tipo] = [];
        grupos[u.tipo].push(u);
      });

      const gruposHTML = Object.entries(grupos).map(([tipo, unidades]) => `
        <div style="margin-bottom:12px;">
          <div style="font-size:11px;font-weight:800;text-transform:uppercase;letter-spacing:0.8px;color:#0054a6;margin-bottom:6px;padding-bottom:4px;border-bottom:1.5px solid #e2e8f0;">
            ${LABELS_TIPO[tipo] || tipo}
          </div>
          ${unidades.map(u => `
            <div style="display:flex;justify-content:space-between;align-items:flex-start;padding:7px 0;border-bottom:1px solid #f1f5f9;gap:10px;">
              <div>
                <div style="font-size:12px;font-weight:700;color:#1e293b;">${u.nome}</div>
                ${u.endereco ? `<div style="font-size:10.5px;color:#64748b;margin-top:2px;">📍 ${u.endereco}</div>` : ''}
              </div>
              ${u.telefone ? `<div style="font-size:11px;color:#0054a6;font-weight:600;white-space:nowrap;">📞 ${u.telefone}</div>` : ''}
            </div>`).join('')}
        </div>`).join('');

      redeHTML = `
        <div style="margin-top:20px;border:1.5px solid #e2e8f0;border-radius:14px;overflow:hidden;">
          <div style="background:linear-gradient(90deg,#003d7a,#0054a6);padding:13px 16px;display:flex;align-items:center;gap:10px;">
            <span style="font-size:16px;">🗺</span>
            <span style="color:white;font-weight:900;font-size:13px;text-transform:uppercase;letter-spacing:0.7px;">Rede de Atendimento — Manaus/AM</span>
          </div>
          <div style="padding:16px 18px;background:white;">
            ${gruposHTML}
          </div>
        </div>`;
    }

    // ── Rodapé ──
    const rodapeHTML = `
      <div style="margin-top:22px;padding:12px 16px;background:#f8fafc;border-radius:10px;border:1px solid #e2e8f0;text-align:center;">
        <div style="font-size:10.5px;color:#475569;font-weight:500;">Esta cotação é informativa e está sujeita a confirmação. Gerada em ${hoje}.</div>
        <div style="font-size:9px;color:#94a3b8;margin-top:4px;">Desenvolvido por Narry</div>
      </div>`;

    return `
      <div style="font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;max-width:600px;margin:0 auto;">
        ${headerHTML}
        ${clienteHTML}
        ${corretorHTML}
        ${avisoHTML}
        ${benefHTML}
        ${resumoHTML}
        ${redeHTML}
        ${rodapeHTML}
      </div>`;
  }

  function abrir(htmlContent) {
    document.getElementById('printArea').innerHTML = htmlContent;
    document.getElementById('pdfModal').classList.add('open');
  }

  function fechar() {
    document.getElementById('pdfModal').classList.remove('open');
  }

  function imprimir() {
    const conteudo = document.getElementById('printArea').innerHTML;
    const janela = window.open('', '_blank', 'width=720,height=960');
    janela.document.write(`<!DOCTYPE html>
<html lang="pt-br">
<head>
  <meta charset="UTF-8">
  <title>Cotação ${new Date().toLocaleDateString('pt-BR')}</title>
  <style>
    *{box-sizing:border-box;margin:0;padding:0;}
    body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;background:white;padding:28px;max-width:680px;margin:0 auto;}
    @media print{body{padding:10px;}@page{margin:12mm;size:A4;}}
  </style>
</head>
<body>${conteudo}
<script>window.onload=()=>setTimeout(()=>window.print(),400);<\/script>
</body></html>`);
    janela.document.close();
  }

  return { gerarHTML, abrir, fechar, imprimir };
})();
