-- =====================================================
-- CotaçãoPRO — Schema Supabase
-- Execute este SQL no Supabase SQL Editor
-- =====================================================

-- Extensões
create extension if not exists "uuid-ossp";

-- ─────────────────────────────────────────
-- TABELA: perfis de usuário
-- ─────────────────────────────────────────
create table public.profiles (
  id            uuid references auth.users on delete cascade primary key,
  nome          text not null default '',
  telefone      text default '',
  susep         text default '',
  email         text default '',
  plano         text not null default 'gratis', -- 'gratis' | 'pro' | 'corretora' | 'master'
  plano_ativo   boolean not null default true,
  hotmart_id    text default '',           -- ID da assinatura no Hotmart
  cotacoes_mes  integer not null default 0,
  ultimo_reset  date default current_date,
  ultimo_ip     text default '',
  ultima_sessao text default '',           -- token da sessão ativa
  criado_em     timestamptz default now(),
  atualizado_em timestamptz default now()
);

-- RLS
alter table public.profiles enable row level security;

create policy "Usuário vê só o próprio perfil"
  on public.profiles for select
  using (auth.uid() = id);

create policy "Usuário edita só o próprio perfil"
  on public.profiles for update
  using (auth.uid() = id);

create policy "Master vê tudo"
  on public.profiles for all
  using (
    exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.plano = 'master'
    )
  );

-- Trigger: criar perfil ao registrar usuário
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer as $$
begin
  insert into public.profiles (id, email, nome)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'nome', '')
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- ─────────────────────────────────────────
-- TABELA: operadoras
-- ─────────────────────────────────────────
create table public.operadoras (
  id          uuid default uuid_generate_v4() primary key,
  nome        text not null,              -- ex: 'HAPVIDA'
  logo_url    text default '',
  cor_primaria text default '#0054a6',
  ativo       boolean default true,
  ordem       integer default 0,
  criado_em   timestamptz default now()
);

alter table public.operadoras enable row level security;

create policy "Todos leem operadoras ativas"
  on public.operadoras for select
  using (ativo = true);

create policy "Master gerencia operadoras"
  on public.operadoras for all
  using (
    exists (select 1 from public.profiles p where p.id = auth.uid() and p.plano = 'master')
  );

-- ─────────────────────────────────────────
-- TABELA: tipos de contrato
-- ex: INDIVIDUAL, SUPER SIMPLES, SISPEAM MANAUS
-- ─────────────────────────────────────────
create table public.tipos_contrato (
  id           uuid default uuid_generate_v4() primary key,
  operadora_id uuid references public.operadoras on delete cascade,
  nome         text not null,
  ativo        boolean default true,
  ordem        integer default 0
);

alter table public.tipos_contrato enable row level security;
create policy "Todos leem" on public.tipos_contrato for select using (ativo = true);
create policy "Master gerencia" on public.tipos_contrato for all
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.plano = 'master'));

-- ─────────────────────────────────────────
-- TABELA: planos
-- ex: NOSSO MÉDICO, NOSSO PLANO, AFFIX MANAUS
-- ─────────────────────────────────────────
create table public.planos (
  id               uuid default uuid_generate_v4() primary key,
  tipo_contrato_id uuid references public.tipos_contrato on delete cascade,
  nome             text not null,
  ativo            boolean default true,
  ordem            integer default 0
);

alter table public.planos enable row level security;
create policy "Todos leem" on public.planos for select using (ativo = true);
create policy "Master gerencia" on public.planos for all
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.plano = 'master'));

-- ─────────────────────────────────────────
-- TABELA: tabelas de preço
-- Cada linha = 1 faixa etária + cobertura + copart
-- ─────────────────────────────────────────
create table public.tabela_precos (
  id           uuid default uuid_generate_v4() primary key,
  plano_id     uuid references public.planos on delete cascade,
  copart       text not null,   -- 'PARCIAL' | 'TOTAL'
  faixa        text not null,   -- '0-18' | '19-23' | ...
  cobertura    text not null,   -- 'amb' | 'enf' | 'apt'
  valor        numeric(10,2) not null,
  valor_desc   numeric(10,2),   -- valor com desconto (se null, aplica 15%)
  ativo        boolean default true,
  atualizado_em timestamptz default now()
);

alter table public.tabela_precos enable row level security;
create policy "Todos leem" on public.tabela_precos for select using (ativo = true);
create policy "Master gerencia" on public.tabela_precos for all
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.plano = 'master'));

-- ─────────────────────────────────────────
-- TABELA: rede de atendimento
-- Hospitais, clínicas, etc por operadora/cidade
-- ─────────────────────────────────────────
create table public.rede_atendimento (
  id           uuid default uuid_generate_v4() primary key,
  operadora_id uuid references public.operadoras on delete cascade,
  cidade       text not null,    -- ex: 'Manaus'
  estado       text not null,    -- ex: 'AM'
  tipo         text not null,    -- 'hospital' | 'hapClinica' | 'prontoAtendimento' | 'laboratorio'
  nome         text not null,
  endereco     text default '',
  telefone     text default '',
  ativo        boolean default true,
  ordem        integer default 0
);

alter table public.rede_atendimento enable row level security;
create policy "Todos leem rede ativa"
  on public.rede_atendimento for select using (ativo = true);
create policy "Master gerencia rede"
  on public.rede_atendimento for all
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.plano = 'master'));

-- ─────────────────────────────────────────
-- TABELA: histórico de cotações
-- ─────────────────────────────────────────
create table public.cotacoes (
  id           uuid default uuid_generate_v4() primary key,
  user_id      uuid references auth.users on delete cascade,
  operadora    text not null,
  tipo         text not null,
  plano        text not null,
  cliente      text default '',
  vidas        integer not null default 1,
  total_enf    numeric(10,2) default 0,
  total_apt    numeric(10,2) default 0,
  total_amb    numeric(10,2) default 0,
  enviado_wa   boolean default false,
  payload      jsonb,    -- snapshot completo da cotação
  criado_em    timestamptz default now()
);

alter table public.cotacoes enable row level security;

create policy "Usuário vê próprias cotações"
  on public.cotacoes for select using (auth.uid() = user_id);

create policy "Usuário cria cotações"
  on public.cotacoes for insert with check (auth.uid() = user_id);

create policy "Master vê tudo"
  on public.cotacoes for all
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.plano = 'master'));

-- ─────────────────────────────────────────
-- TABELA: logs de sessão (anti-compartilhamento)
-- ─────────────────────────────────────────
create table public.session_logs (
  id         uuid default uuid_generate_v4() primary key,
  user_id    uuid references auth.users on delete cascade,
  token      text not null,
  ip         text default '',
  user_agent text default '',
  criado_em  timestamptz default now()
);

alter table public.session_logs enable row level security;
create policy "Usuário gerencia própria sessão"
  on public.session_logs for all using (auth.uid() = user_id);

-- ─────────────────────────────────────────
-- DADOS INICIAIS — Operadora Hapvida
-- ─────────────────────────────────────────
insert into public.operadoras (id, nome, cor_primaria, ativo, ordem)
values ('00000000-0000-0000-0000-000000000001', 'HAPVIDA', '#0054a6', true, 1);

-- Tipos de contrato
insert into public.tipos_contrato (id, operadora_id, nome, ativo, ordem) values
('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001', 'INDIVIDUAL', true, 1),
('10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000001', 'SUPER SIMPLES', true, 2),
('10000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000001', 'SISPEAM MANAUS', true, 3);

-- Planos
insert into public.planos (id, tipo_contrato_id, nome, ativo, ordem) values
('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'NOSSO PLANO', true, 1),
('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', 'NOSSO MÉDICO', true, 2),
('20000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000002', 'NOSSO PLANO', true, 1),
('20000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000002', 'NOSSO MÉDICO', true, 2),
('20000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000003', 'AFFIX MANAUS', true, 1);

-- ─────────────────────────────────────────
-- DADOS INICIAIS — Rede Hapvida Manaus
-- ─────────────────────────────────────────
insert into public.rede_atendimento (operadora_id, cidade, estado, tipo, nome, endereco, telefone, ordem) values
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'hospital', 'Hospital Hapvida Manaus', 'Av. Mário Ypiranga, 3580 - Adrianópolis', '(92) 3216-5500', 1),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'hospital', 'Hospital Hapvida Leste', 'Av. Autaz Mirim, 9281 - Cidade Nova', '(92) 3216-5600', 2),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'hapClinica', 'HapClínica Adrianópolis', 'Av. Mário Ypiranga, 3580 - Adrianópolis', '(92) 3216-5501', 3),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'hapClinica', 'HapClínica Aleixo', 'R. Silva Ramos, 1 - Aleixo', '(92) 3216-5502', 4),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'hapClinica', 'HapClínica Cidade Nova', 'Av. Autaz Mirim, 9281 - Cidade Nova', '(92) 3216-5503', 5),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'hapClinica', 'HapClínica Parque 10', 'Av. Constantino Nery, 3000 - Parque 10', '(92) 3216-5504', 6),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'hapClinica', 'HapClínica Ponta Negra', 'Av. Coronel Teixeira, 5705 - Ponta Negra', '(92) 3216-5505', 7),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'prontoAtendimento', 'Pronto Atendimento Adrianópolis', 'Av. Mário Ypiranga, 3580 - Adrianópolis', '(92) 3216-5510', 8),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'prontoAtendimento', 'Pronto Atendimento Cidade Nova', 'Av. Autaz Mirim, 9281 - Cidade Nova', '(92) 3216-5511', 9),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'laboratorio', 'Hapvida Lab Adrianópolis', 'Av. Mário Ypiranga, 3580 - Adrianópolis', '(92) 3216-5520', 10),
('00000000-0000-0000-0000-000000000001', 'Manaus', 'AM', 'laboratorio', 'Hapvida Lab Cidade Nova', 'Av. Autaz Mirim, 9281 - Cidade Nova', '(92) 3216-5521', 11);

-- ─────────────────────────────────────────
-- INSERIR PREÇOS — INDIVIDUAL / NOSSO PLANO
-- ─────────────────────────────────────────
-- PARCIAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor) values
('20000000-0000-0000-0000-000000000001','PARCIAL','0-18','amb',218.13),
('20000000-0000-0000-0000-000000000001','PARCIAL','0-18','enf',326.65),
('20000000-0000-0000-0000-000000000001','PARCIAL','0-18','apt',488.04),
('20000000-0000-0000-0000-000000000001','PARCIAL','19-23','amb',287.34),
('20000000-0000-0000-0000-000000000001','PARCIAL','19-23','enf',429.95),
('20000000-0000-0000-0000-000000000001','PARCIAL','19-23','apt',642.98),
('20000000-0000-0000-0000-000000000001','PARCIAL','24-28','amb',327.60),
('20000000-0000-0000-0000-000000000001','PARCIAL','24-28','enf',493.87),
('20000000-0000-0000-0000-000000000001','PARCIAL','24-28','apt',738.85),
('20000000-0000-0000-0000-000000000001','PARCIAL','29-33','amb',365.48),
('20000000-0000-0000-0000-000000000001','PARCIAL','29-33','enf',552.67),
('20000000-0000-0000-0000-000000000001','PARCIAL','29-33','apt',827.05),
('20000000-0000-0000-0000-000000000001','PARCIAL','34-38','amb',384.65),
('20000000-0000-0000-0000-000000000001','PARCIAL','34-38','enf',580.11),
('20000000-0000-0000-0000-000000000001','PARCIAL','34-38','apt',868.21),
('20000000-0000-0000-0000-000000000001','PARCIAL','39-43','amb',431.87),
('20000000-0000-0000-0000-000000000001','PARCIAL','39-43','enf',655.02),
('20000000-0000-0000-0000-000000000001','PARCIAL','39-43','apt',980.58),
('20000000-0000-0000-0000-000000000001','PARCIAL','44-48','amb',528.17),
('20000000-0000-0000-0000-000000000001','PARCIAL','44-48','enf',798.28),
('20000000-0000-0000-0000-000000000001','PARCIAL','44-48','apt',1195.46),
('20000000-0000-0000-0000-000000000001','PARCIAL','49-53','amb',732.65),
('20000000-0000-0000-0000-000000000001','PARCIAL','49-53','enf',1100.16),
('20000000-0000-0000-0000-000000000001','PARCIAL','49-53','apt',1648.27),
('20000000-0000-0000-0000-000000000001','PARCIAL','54-58','amb',987.73),
('20000000-0000-0000-0000-000000000001','PARCIAL','54-58','enf',1483.87),
('20000000-0000-0000-0000-000000000001','PARCIAL','54-58','apt',2223.82),
('20000000-0000-0000-0000-000000000001','PARCIAL','59+','amb',1282.89),
('20000000-0000-0000-0000-000000000001','PARCIAL','59+','enf',1927.88),
('20000000-0000-0000-0000-000000000001','PARCIAL','59+','apt',2889.81);
-- TOTAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor) values
('20000000-0000-0000-0000-000000000001','TOTAL','0-18','amb',139.89),
('20000000-0000-0000-0000-000000000001','TOTAL','0-18','enf',233.42),
('20000000-0000-0000-0000-000000000001','TOTAL','0-18','apt',348.19),
('20000000-0000-0000-0000-000000000001','TOTAL','19-23','amb',183.83),
('20000000-0000-0000-0000-000000000001','TOTAL','19-23','enf',306.88),
('20000000-0000-0000-0000-000000000001','TOTAL','19-23','apt',458.38),
('20000000-0000-0000-0000-000000000001','TOTAL','24-28','amb',209.39),
('20000000-0000-0000-0000-000000000001','TOTAL','24-28','enf',352.33),
('20000000-0000-0000-0000-000000000001','TOTAL','24-28','apt',526.56),
('20000000-0000-0000-0000-000000000001','TOTAL','29-33','amb',233.44),
('20000000-0000-0000-0000-000000000001','TOTAL','29-33','enf',394.15),
('20000000-0000-0000-0000-000000000001','TOTAL','29-33','apt',589.29),
('20000000-0000-0000-0000-000000000001','TOTAL','34-38','amb',245.61),
('20000000-0000-0000-0000-000000000001','TOTAL','34-38','enf',413.67),
('20000000-0000-0000-0000-000000000001','TOTAL','34-38','apt',618.56),
('20000000-0000-0000-0000-000000000001','TOTAL','39-43','amb',275.59),
('20000000-0000-0000-0000-000000000001','TOTAL','39-43','enf',466.95),
('20000000-0000-0000-0000-000000000001','TOTAL','39-43','apt',698.47),
('20000000-0000-0000-0000-000000000001','TOTAL','44-48','amb',336.73),
('20000000-0000-0000-0000-000000000001','TOTAL','44-48','enf',568.83),
('20000000-0000-0000-0000-000000000001','TOTAL','44-48','apt',851.29),
('20000000-0000-0000-0000-000000000001','TOTAL','49-53','amb',466.55),
('20000000-0000-0000-0000-000000000001','TOTAL','49-53','enf',783.52),
('20000000-0000-0000-0000-000000000001','TOTAL','49-53','apt',1173.32),
('20000000-0000-0000-0000-000000000001','TOTAL','54-58','amb',628.50),
('20000000-0000-0000-0000-000000000001','TOTAL','54-58','enf',1056.40),
('20000000-0000-0000-0000-000000000001','TOTAL','54-58','apt',1582.63),
('20000000-0000-0000-0000-000000000001','TOTAL','59+','amb',815.90),
('20000000-0000-0000-0000-000000000001','TOTAL','59+','enf',1372.17),
('20000000-0000-0000-0000-000000000001','TOTAL','59+','apt',2056.26);

-- INDIVIDUAL / NOSSO MÉDICO — PARCIAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor) values
('20000000-0000-0000-0000-000000000002','PARCIAL','0-18','enf',294.37),
('20000000-0000-0000-0000-000000000002','PARCIAL','0-18','apt',439.62),
('20000000-0000-0000-0000-000000000002','PARCIAL','19-23','enf',387.34),
('20000000-0000-0000-0000-000000000002','PARCIAL','19-23','apt',579.07),
('20000000-0000-0000-0000-000000000002','PARCIAL','24-28','enf',444.86),
('20000000-0000-0000-0000-000000000002','PARCIAL','24-28','apt',665.35),
('20000000-0000-0000-0000-000000000002','PARCIAL','29-33','enf',497.78),
('20000000-0000-0000-0000-000000000002','PARCIAL','29-33','apt',744.73),
('20000000-0000-0000-0000-000000000002','PARCIAL','34-38','enf',522.48),
('20000000-0000-0000-0000-000000000002','PARCIAL','34-38','apt',781.77),
('20000000-0000-0000-0000-000000000002','PARCIAL','39-43','enf',589.90),
('20000000-0000-0000-0000-000000000002','PARCIAL','39-43','apt',882.90),
('20000000-0000-0000-0000-000000000002','PARCIAL','44-48','enf',718.83),
('20000000-0000-0000-0000-000000000002','PARCIAL','44-48','apt',1076.29),
('20000000-0000-0000-0000-000000000002','PARCIAL','49-53','enf',990.52),
('20000000-0000-0000-0000-000000000002','PARCIAL','49-53','apt',1483.82),
('20000000-0000-0000-0000-000000000002','PARCIAL','54-58','enf',1335.85),
('20000000-0000-0000-0000-000000000002','PARCIAL','54-58','apt',2001.81),
('20000000-0000-0000-0000-000000000002','PARCIAL','59+','enf',1735.45),
('20000000-0000-0000-0000-000000000002','PARCIAL','59+','apt',2601.20);
-- TOTAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor) values
('20000000-0000-0000-0000-000000000002','TOTAL','0-18','enf',210.46),
('20000000-0000-0000-0000-000000000002','TOTAL','0-18','apt',313.76),
('20000000-0000-0000-0000-000000000002','TOTAL','19-23','enf',276.58),
('20000000-0000-0000-0000-000000000002','TOTAL','19-23','apt',412.93),
('20000000-0000-0000-0000-000000000002','TOTAL','24-28','enf',317.49),
('20000000-0000-0000-0000-000000000002','TOTAL','24-28','apt',474.29),
('20000000-0000-0000-0000-000000000002','TOTAL','29-33','enf',355.13),
('20000000-0000-0000-0000-000000000002','TOTAL','29-33','apt',530.74),
('20000000-0000-0000-0000-000000000002','TOTAL','34-38','enf',372.69),
('20000000-0000-0000-0000-000000000002','TOTAL','34-38','apt',557.08),
('20000000-0000-0000-0000-000000000002','TOTAL','39-43','enf',420.64),
('20000000-0000-0000-0000-000000000002','TOTAL','39-43','apt',629.00),
('20000000-0000-0000-0000-000000000002','TOTAL','44-48','enf',512.33),
('20000000-0000-0000-0000-000000000002','TOTAL','44-48','apt',766.53),
('20000000-0000-0000-0000-000000000002','TOTAL','49-53','enf',705.55),
('20000000-0000-0000-0000-000000000002','TOTAL','49-53','apt',1056.35),
('20000000-0000-0000-0000-000000000002','TOTAL','54-58','enf',951.15),
('20000000-0000-0000-0000-000000000002','TOTAL','54-58','apt',1424.73),
('20000000-0000-0000-0000-000000000002','TOTAL','59+','enf',1235.34),
('20000000-0000-0000-0000-000000000002','TOTAL','59+','apt',1850.99);

-- SUPER SIMPLES / NOSSO PLANO — PARCIAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor) values
('20000000-0000-0000-0000-000000000003','PARCIAL','0-18','amb',177.51),
('20000000-0000-0000-0000-000000000003','PARCIAL','0-18','enf',244.77),
('20000000-0000-0000-0000-000000000003','PARCIAL','0-18','apt',366.48),
('20000000-0000-0000-0000-000000000003','PARCIAL','19-23','amb',198.81),
('20000000-0000-0000-0000-000000000003','PARCIAL','19-23','enf',274.14),
('20000000-0000-0000-0000-000000000003','PARCIAL','19-23','apt',410.46),
('20000000-0000-0000-0000-000000000003','PARCIAL','24-28','amb',222.67),
('20000000-0000-0000-0000-000000000003','PARCIAL','24-28','enf',307.04),
('20000000-0000-0000-0000-000000000003','PARCIAL','24-28','apt',459.72),
('20000000-0000-0000-0000-000000000003','PARCIAL','29-33','amb',256.07),
('20000000-0000-0000-0000-000000000003','PARCIAL','29-33','enf',353.10),
('20000000-0000-0000-0000-000000000003','PARCIAL','29-33','apt',528.68),
('20000000-0000-0000-0000-000000000003','PARCIAL','34-38','amb',294.48),
('20000000-0000-0000-0000-000000000003','PARCIAL','34-38','enf',406.07),
('20000000-0000-0000-0000-000000000003','PARCIAL','34-38','apt',607.98),
('20000000-0000-0000-0000-000000000003','PARCIAL','39-43','amb',350.43),
('20000000-0000-0000-0000-000000000003','PARCIAL','39-43','enf',483.22),
('20000000-0000-0000-0000-000000000003','PARCIAL','39-43','apt',723.50),
('20000000-0000-0000-0000-000000000003','PARCIAL','44-48','amb',438.04),
('20000000-0000-0000-0000-000000000003','PARCIAL','44-48','enf',604.03),
('20000000-0000-0000-0000-000000000003','PARCIAL','44-48','apt',904.38),
('20000000-0000-0000-0000-000000000003','PARCIAL','49-53','amb',547.55),
('20000000-0000-0000-0000-000000000003','PARCIAL','49-53','enf',755.04),
('20000000-0000-0000-0000-000000000003','PARCIAL','49-53','apt',1130.48),
('20000000-0000-0000-0000-000000000003','PARCIAL','54-58','amb',930.84),
('20000000-0000-0000-0000-000000000003','PARCIAL','54-58','enf',1283.57),
('20000000-0000-0000-0000-000000000003','PARCIAL','54-58','apt',1921.82),
('20000000-0000-0000-0000-000000000003','PARCIAL','59+','amb',1042.54),
('20000000-0000-0000-0000-000000000003','PARCIAL','59+','enf',1437.60),
('20000000-0000-0000-0000-000000000003','PARCIAL','59+','apt',2152.44);
-- TOTAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor) values
('20000000-0000-0000-0000-000000000003','TOTAL','0-18','amb',113.87),
('20000000-0000-0000-0000-000000000003','TOTAL','0-18','enf',183.63),
('20000000-0000-0000-0000-000000000003','TOTAL','0-18','apt',274.75),
('20000000-0000-0000-0000-000000000003','TOTAL','19-23','amb',127.53),
('20000000-0000-0000-0000-000000000003','TOTAL','19-23','enf',205.67),
('20000000-0000-0000-0000-000000000003','TOTAL','19-23','apt',307.72),
('20000000-0000-0000-0000-000000000003','TOTAL','24-28','amb',142.83),
('20000000-0000-0000-0000-000000000003','TOTAL','24-28','enf',230.35),
('20000000-0000-0000-0000-000000000003','TOTAL','24-28','apt',344.65),
('20000000-0000-0000-0000-000000000003','TOTAL','29-33','amb',164.25),
('20000000-0000-0000-0000-000000000003','TOTAL','29-33','enf',264.90),
('20000000-0000-0000-0000-000000000003','TOTAL','29-33','apt',396.35),
('20000000-0000-0000-0000-000000000003','TOTAL','34-38','amb',188.89),
('20000000-0000-0000-0000-000000000003','TOTAL','34-38','enf',304.64),
('20000000-0000-0000-0000-000000000003','TOTAL','34-38','apt',455.80),
('20000000-0000-0000-0000-000000000003','TOTAL','39-43','amb',224.78),
('20000000-0000-0000-0000-000000000003','TOTAL','39-43','enf',362.52),
('20000000-0000-0000-0000-000000000003','TOTAL','39-43','apt',542.40),
('20000000-0000-0000-0000-000000000003','TOTAL','44-48','amb',280.98),
('20000000-0000-0000-0000-000000000003','TOTAL','44-48','enf',453.15),
('20000000-0000-0000-0000-000000000003','TOTAL','44-48','apt',678.00),
('20000000-0000-0000-0000-000000000003','TOTAL','49-53','amb',351.23),
('20000000-0000-0000-0000-000000000003','TOTAL','49-53','enf',566.44),
('20000000-0000-0000-0000-000000000003','TOTAL','49-53','apt',847.50),
('20000000-0000-0000-0000-000000000003','TOTAL','54-58','amb',597.09),
('20000000-0000-0000-0000-000000000003','TOTAL','54-58','enf',962.95),
('20000000-0000-0000-0000-000000000003','TOTAL','54-58','apt',1440.75),
('20000000-0000-0000-0000-000000000003','TOTAL','59+','amb',668.74),
('20000000-0000-0000-0000-000000000003','TOTAL','59+','enf',1078.50),
('20000000-0000-0000-0000-000000000003','TOTAL','59+','apt',1613.64);

-- SUPER SIMPLES / NOSSO MÉDICO — PARCIAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor) values
('20000000-0000-0000-0000-000000000004','PARCIAL','0-18','enf',220.45),
('20000000-0000-0000-0000-000000000004','PARCIAL','0-18','apt',329.98),
('20000000-0000-0000-0000-000000000004','PARCIAL','19-23','enf',246.90),
('20000000-0000-0000-0000-000000000004','PARCIAL','19-23','apt',369.58),
('20000000-0000-0000-0000-000000000004','PARCIAL','24-28','enf',276.53),
('20000000-0000-0000-0000-000000000004','PARCIAL','24-28','apt',413.93),
('20000000-0000-0000-0000-000000000004','PARCIAL','29-33','enf',318.01),
('20000000-0000-0000-0000-000000000004','PARCIAL','29-33','apt',476.02),
('20000000-0000-0000-0000-000000000004','PARCIAL','34-38','enf',365.71),
('20000000-0000-0000-0000-000000000004','PARCIAL','34-38','apt',547.42),
('20000000-0000-0000-0000-000000000004','PARCIAL','39-43','enf',435.19),
('20000000-0000-0000-0000-000000000004','PARCIAL','39-43','apt',651.43),
('20000000-0000-0000-0000-000000000004','PARCIAL','44-48','enf',543.99),
('20000000-0000-0000-0000-000000000004','PARCIAL','44-48','apt',814.29),
('20000000-0000-0000-0000-000000000004','PARCIAL','49-53','enf',679.99),
('20000000-0000-0000-0000-000000000004','PARCIAL','49-53','apt',1017.86),
('20000000-0000-0000-0000-000000000004','PARCIAL','54-58','enf',1155.98),
('20000000-0000-0000-0000-000000000004','PARCIAL','54-58','apt',1730.36),
('20000000-0000-0000-0000-000000000004','PARCIAL','59+','enf',1294.70),
('20000000-0000-0000-0000-000000000004','PARCIAL','59+','apt',1938.00);
-- TOTAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor) values
('20000000-0000-0000-0000-000000000004','TOTAL','0-18','enf',165.43),
('20000000-0000-0000-0000-000000000004','TOTAL','0-18','apt',247.13),
('20000000-0000-0000-0000-000000000004','TOTAL','19-23','enf',185.28),
('20000000-0000-0000-0000-000000000004','TOTAL','19-23','apt',277.12),
('20000000-0000-0000-0000-000000000004','TOTAL','24-28','enf',207.51),
('20000000-0000-0000-0000-000000000004','TOTAL','24-28','apt',310.37),
('20000000-0000-0000-0000-000000000004','TOTAL','29-33','enf',238.64),
('20000000-0000-0000-0000-000000000004','TOTAL','29-33','apt',356.93),
('20000000-0000-0000-0000-000000000004','TOTAL','34-38','enf',274.44),
('20000000-0000-0000-0000-000000000004','TOTAL','34-38','apt',410.47),
('20000000-0000-0000-0000-000000000004','TOTAL','39-43','enf',326.58),
('20000000-0000-0000-0000-000000000004','TOTAL','39-43','apt',488.46),
('20000000-0000-0000-0000-000000000004','TOTAL','44-48','enf',408.23),
('20000000-0000-0000-0000-000000000004','TOTAL','44-48','apt',610.58),
('20000000-0000-0000-0000-000000000004','TOTAL','49-53','enf',510.29),
('20000000-0000-0000-0000-000000000004','TOTAL','49-53','apt',763.23),
('20000000-0000-0000-0000-000000000004','TOTAL','54-58','enf',867.49),
('20000000-0000-0000-0000-000000000004','TOTAL','54-58','apt',1297.49),
('20000000-0000-0000-0000-000000000004','TOTAL','59+','enf',971.59),
('20000000-0000-0000-0000-000000000004','TOTAL','59+','apt',1453.19);

-- SISPEAM MANAUS / AFFIX MANAUS — PARCIAL (com valor_desc = desconto 15%)
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor, valor_desc) values
('20000000-0000-0000-0000-000000000005','PARCIAL','0-18','amb',170.78,145.16),
('20000000-0000-0000-0000-000000000005','PARCIAL','0-18','enf',235.48,200.16),
('20000000-0000-0000-0000-000000000005','PARCIAL','0-18','apt',352.48,299.61),
('20000000-0000-0000-0000-000000000005','PARCIAL','19-23','amb',191.28,162.59),
('20000000-0000-0000-0000-000000000005','PARCIAL','19-23','enf',263.73,224.17),
('20000000-0000-0000-0000-000000000005','PARCIAL','19-23','apt',394.78,335.56),
('20000000-0000-0000-0000-000000000005','PARCIAL','24-28','amb',214.24,182.10),
('20000000-0000-0000-0000-000000000005','PARCIAL','24-28','enf',295.38,251.07),
('20000000-0000-0000-0000-000000000005','PARCIAL','24-28','apt',442.15,375.83),
('20000000-0000-0000-0000-000000000005','PARCIAL','29-33','amb',246.38,209.42),
('20000000-0000-0000-0000-000000000005','PARCIAL','29-33','enf',339.69,288.74),
('20000000-0000-0000-0000-000000000005','PARCIAL','29-33','apt',508.47,432.20),
('20000000-0000-0000-0000-000000000005','PARCIAL','34-38','amb',283.33,240.83),
('20000000-0000-0000-0000-000000000005','PARCIAL','34-38','enf',390.65,332.05),
('20000000-0000-0000-0000-000000000005','PARCIAL','34-38','apt',584.74,497.03),
('20000000-0000-0000-0000-000000000005','PARCIAL','39-43','amb',337.17,286.59),
('20000000-0000-0000-0000-000000000005','PARCIAL','39-43','enf',464.87,395.14),
('20000000-0000-0000-0000-000000000005','PARCIAL','39-43','apt',695.84,591.46),
('20000000-0000-0000-0000-000000000005','PARCIAL','44-48','amb',421.47,358.25),
('20000000-0000-0000-0000-000000000005','PARCIAL','44-48','enf',581.08,493.92),
('20000000-0000-0000-0000-000000000005','PARCIAL','44-48','apt',869.79,739.32),
('20000000-0000-0000-0000-000000000005','PARCIAL','49-53','amb',526.83,447.81),
('20000000-0000-0000-0000-000000000005','PARCIAL','49-53','enf',726.36,617.41),
('20000000-0000-0000-0000-000000000005','PARCIAL','49-53','apt',1087.25,924.16),
('20000000-0000-0000-0000-000000000005','PARCIAL','54-58','amb',895.62,761.28),
('20000000-0000-0000-0000-000000000005','PARCIAL','54-58','enf',1234.81,1049.59),
('20000000-0000-0000-0000-000000000005','PARCIAL','54-58','apt',1848.32,1571.07),
('20000000-0000-0000-0000-000000000005','PARCIAL','59+','amb',1003.09,852.63),
('20000000-0000-0000-0000-000000000005','PARCIAL','59+','enf',1382.98,1175.53),
('20000000-0000-0000-0000-000000000005','PARCIAL','59+','apt',2070.12,1759.60);
-- TOTAL
insert into public.tabela_precos (plano_id, copart, faixa, cobertura, valor, valor_desc) values
('20000000-0000-0000-0000-000000000005','TOTAL','0-18','amb',109.59,93.15),
('20000000-0000-0000-0000-000000000005','TOTAL','0-18','enf',176.69,150.19),
('20000000-0000-0000-0000-000000000005','TOTAL','0-18','apt',264.29,224.65),
('20000000-0000-0000-0000-000000000005','TOTAL','19-23','amb',122.75,104.34),
('20000000-0000-0000-0000-000000000005','TOTAL','19-23','enf',197.88,168.20),
('20000000-0000-0000-0000-000000000005','TOTAL','19-23','apt',296.00,251.60),
('20000000-0000-0000-0000-000000000005','TOTAL','24-28','amb',137.47,116.85),
('20000000-0000-0000-0000-000000000005','TOTAL','24-28','enf',221.63,188.39),
('20000000-0000-0000-0000-000000000005','TOTAL','24-28','apt',331.53,281.80),
('20000000-0000-0000-0000-000000000005','TOTAL','29-33','amb',158.09,134.38),
('20000000-0000-0000-0000-000000000005','TOTAL','29-33','enf',254.87,216.64),
('20000000-0000-0000-0000-000000000005','TOTAL','29-33','apt',381.25,324.06),
('20000000-0000-0000-0000-000000000005','TOTAL','34-38','amb',181.81,154.54),
('20000000-0000-0000-0000-000000000005','TOTAL','34-38','enf',293.11,249.14),
('20000000-0000-0000-0000-000000000005','TOTAL','34-38','apt',438.44,372.67),
('20000000-0000-0000-0000-000000000005','TOTAL','39-43','amb',216.35,183.90),
('20000000-0000-0000-0000-000000000005','TOTAL','39-43','enf',348.80,296.48),
('20000000-0000-0000-0000-000000000005','TOTAL','39-43','apt',521.75,443.49),
('20000000-0000-0000-0000-000000000005','TOTAL','44-48','amb',270.44,229.87),
('20000000-0000-0000-0000-000000000005','TOTAL','44-48','enf',436.00,370.60),
('20000000-0000-0000-0000-000000000005','TOTAL','44-48','apt',652.19,554.36),
('20000000-0000-0000-0000-000000000005','TOTAL','49-53','amb',338.05,287.34),
('20000000-0000-0000-0000-000000000005','TOTAL','49-53','enf',545.00,463.25),
('20000000-0000-0000-0000-000000000005','TOTAL','49-53','apt',815.23,692.95),
('20000000-0000-0000-0000-000000000005','TOTAL','54-58','amb',574.68,488.48),
('20000000-0000-0000-0000-000000000005','TOTAL','54-58','enf',926.51,787.53),
('20000000-0000-0000-0000-000000000005','TOTAL','54-58','apt',1385.90,1178.02),
('20000000-0000-0000-0000-000000000005','TOTAL','59+','amb',643.64,547.09),
('20000000-0000-0000-0000-000000000005','TOTAL','59+','enf',1037.68,882.03),
('20000000-0000-0000-0000-000000000005','TOTAL','59+','apt',1552.20,1319.37);
