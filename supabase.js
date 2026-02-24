// ─────────────────────────────────────────────────
// js/supabase.js — Config + cliente Supabase
// ─────────────────────────────────────────────────

const SUPABASE_URL  = 'https://nmsevcixefsyuzrssjip.supabase.co';
const SUPABASE_KEY  = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im5tc2V2Y2l4ZWZzeXV6cnNzamlwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzE5MDMxNTcsImV4cCI6MjA4NzQ3OTE1N30.JCQqA94IxGV_WdtZ_6L19aLle1gg672QYL82-ycVpvc';

// Importado via CDN no HTML
const { createClient } = supabase;
const db = createClient(SUPABASE_URL, SUPABASE_KEY);

// ─────────────────────────────────────────────────
// Helpers de formatação
// ─────────────────────────────────────────────────
const fmt = v => Number(v).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' });

function getFaixa(idade) {
  idade = parseInt(idade);
  if (idade <= 18) return { t: '00 a 18', k: '0-18' };
  if (idade <= 23) return { t: '19 a 23', k: '19-23' };
  if (idade <= 28) return { t: '24 a 28', k: '24-28' };
  if (idade <= 33) return { t: '29 a 33', k: '29-33' };
  if (idade <= 38) return { t: '34 a 38', k: '34-38' };
  if (idade <= 43) return { t: '39 a 43', k: '39-43' };
  if (idade <= 48) return { t: '44 a 48', k: '44-48' };
  if (idade <= 53) return { t: '49 a 53', k: '49-53' };
  if (idade <= 58) return { t: '54 a 58', k: '54-58' };
  return { t: '59 ou +', k: '59+' };
}

// ─────────────────────────────────────────────────
// Toast global
// ─────────────────────────────────────────────────
function showToast(msg, tipo = 'default') {
  const t = document.getElementById('toast');
  if (!t) return;
  t.textContent = msg;
  t.className = `toast toast-${tipo} show`;
  clearTimeout(t._timer);
  t._timer = setTimeout(() => t.classList.remove('show'), 3000);
}
