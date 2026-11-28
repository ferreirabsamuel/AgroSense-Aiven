-- preparo do schema de teste (rode depois do clone por mysqldump; nunca no agrosensea3)
insert into estacao (codigo, nome, latitude, longitude, fuso_utc) values ('HYD01', 'hayden', 40.499000, -107.181000, '-07:00');
insert into sensor (id_estacao, profundidade_solo)
select id_estacao, 4 from estacao where codigo = 'HYD01'
union all
select id_estacao, 24 from estacao where codigo = 'HYD01';
insert into estado_solo (id_estado_solo, nome, fracao_max) values
  (1, 'cheio', 0.00), (2, 'umido', 0.25), (3, 'adequado', 0.50), (4, 'seco', 0.75), (5, 'muito seco', null);
insert into parametro_solo (id_estacao, vigente_desde, capacidade_campo, ponto_murcha, profundidade_mm,
  fracao_gatilho, fracao_critica, chuva_minima_mm, fator_chuva_efetiva, corte_cenarios)
select id_estacao, '2026-01-01', 0.300, 0.120, 610, 0.50, 0.75, 5.00, 0.75, 0.60
from estacao where codigo = 'HYD01';
