-- teste dos perfis de acesso, seguro no banco real: o que grava e desfeito (rollback), o delete mira uma linha
-- que nao existe, o drop mira uma tabela que nao existe, e a procedure nao e chamada (cada chamada grava uma linha)
-- rode com cada usuario (a senha e pedida sem aparecer); o -f segue depois de cada recusa:
--   mysql -u agrosense_ler -p -t -v -f agrosensea3 < sql\testar_perfis.sql
--   mysql -u agrosense_col -p -t -v -f agrosensea3 < sql\testar_perfis.sql
--   mysql -u agrosense_adm -p -t -v -f agrosensea3 < sql\testar_perfis.sql
-- esperado:                   leitura   coleta    administrador
--   1 a 3 (select)            ok        ok        ok
--   4 (tabela usuarios)       negado    negado    ok
--   5 e 6 (insert e update)   negado    ok        ok   (e 7 mostra 0: o rollback desfez)
--   8 (delete)                negado    negado    ok   (0 linhas)
--   9 (drop)                  negado    negado    ok   (so um aviso: a tabela nao existe)
-- o execute da procedure aparece no show grants: show grants for agrosense_col@localhost using agrosense_coleta;

-- 1 a 3: papel ativo e leitura de tabela e view
select current_user(), current_role();
select count(*) as estacoes from estacao;
select count(*) as horas_com_umidade from umidade_perfil_hora;

-- 4: tabela do login
select count(*) as usuarios from usuarios;

-- 5 a 7: grava e desfaz
start transaction;
insert into leitura_clima (id_estacao, horario_utc, chuva_mm, eto_mm)
  select id_estacao, '2000-01-01 00:00:00', 0, 0 from estacao where codigo = 'HYD01';
update leitura_clima set chuva_mm = 1 where horario_utc = '2000-01-01 00:00:00';
rollback;
select count(*) as linhas_de_teste_que_ficaram from leitura_clima where horario_utc = '2000-01-01 00:00:00';

-- 8 e 9: apagar e derrubar
delete from leitura_clima where horario_utc = '2000-01-01 00:00:00';
drop table if exists teste_perfil_inexistente;
