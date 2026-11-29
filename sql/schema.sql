-- usuarios do login (auth.py): 14a tabela do agrosensea3 (12 operacionais + auditoria)
-- perfis de acesso (edital): administrador = tudo e gerencia usuarios; tecnico = ve o painel e registra visitas;
-- consulta = so ve o painel. o padrao e o de menos permissao (consulta)
-- a senha nunca e gravada: so o hash do bcrypt
create table if not exists usuarios (
  id int not null auto_increment,
  nome varchar(100) not null,
  email varchar(255) not null comment 'gravado em minusculas pelo auth.py',
  senha_hash varchar(255) not null comment 'hash bcrypt da senha',
  perfil varchar(15) not null default 'consulta',
  ativo boolean not null default true comment 'false = nao consegue entrar',
  criado_em timestamp not null default now(),
  ultimo_login timestamp null comment 'atualizado a cada login certo',
  primary key (id),
  unique key uk_usuarios_email (email),
  constraint ck_usuarios_perfil check (perfil in ('administrador', 'tecnico', 'consulta'))
);
