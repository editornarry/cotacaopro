// ─────────────────────────────────────────────────
// auth.js — Autenticação CotaçãoPRO
// ─────────────────────────────────────────────────

const Auth = (() => {

  async function login(email, senha) {
    const { data, error } = await db.auth.signInWithPassword({ email, password: senha });
    if (error) throw error;
    return data.user;
  }

  async function registrar(email, senha, nome) {
    const { data, error } = await db.auth.signUp({ email, password: senha });
    if (error) throw error;
    if (data.user) {
      await db.from('profiles').upsert({
        id: data.user.id,
        email,
        nome,
        plano: 'gratis',
        plano_ativo: true,
        cotacoes_mes: 0,
        criado_em: new Date().toISOString()
      });
    }
    return data.user;
  }

  async function logout() {
    await db.auth.signOut();
    window.location.href = 'index.html';
  }

  async function resetSenha(email) {
    const { error } = await db.auth.resetPasswordForEmail(email, {
      redirectTo: window.location.origin + '/index.html'
    });
    if (error) throw error;
  }

  return { login, registrar, logout, resetSenha };
})();

// ─────────────────────────────────────────────────
// requireAuth(masterOnly) — Proteção de páginas
// ─────────────────────────────────────────────────
async function requireAuth(masterOnly = false) {
  try {
    const { data: { session } } = await db.auth.getSession();
    if (!session) { window.location.href = 'index.html'; return null; }

    const { data: perfil } = await db.from('profiles').select('*').eq('id', session.user.id).single();
    if (!perfil) { window.location.href = 'index.html'; return null; }

    if (perfil.plano_ativo === false) {
      await db.auth.signOut();
      window.location.href = 'index.html?blocked=1';
      return null;
    }

    if (masterOnly && perfil.plano !== 'master') {
      window.location.href = 'app.html';
      return null;
    }

    return { user: session.user, perfil };
  } catch (e) {
    console.error('requireAuth error:', e);
    window.location.href = 'index.html';
    return null;
  }
}
