create or replace view umidade_perfil_hora as
select s.id_estacao, l.horario_utc, avg(l.umidade_solo) as umidade_perfil, count(*) as sensores
from leitura_solo l
join sensor s on s.id_sensor = l.id_sensor
where l.umidade_solo is not null
group by s.id_estacao, l.horario_utc
having count(*) = (select count(*) from sensor s2 where s2.id_estacao = s.id_estacao);

create or replace view umidade_atual as
select u.*
from umidade_perfil_hora u
where u.horario_utc = (select max(u2.horario_utc) from umidade_perfil_hora u2 where u2.id_estacao = u.id_estacao);

insert into estacao (codigo, nome, latitude, longitude, fuso_utc)
values ('HYD01', 'hayden', 40.499000, -107.181000, '-07:00');
insert into sensor (id_estacao, profundidade_solo)
select id_estacao, 4 from estacao where codigo = 'HYD01'
union all
select id_estacao, 24 from estacao where codigo = 'HYD01';
insert into praga (nome_comum, nome_cientifico, tipo) values
  ('gorgulho-da-alfafa', 'Hypera postica', 'inseto'),
  ('lagarta-do-cartucho', 'Spodoptera frugiperda', 'inseto'),
  ('lagarta-da-espiga', 'Helicoverpa zea', 'inseto');
insert into estado_solo (id_estado_solo, nome, fracao_max) values
  (1, 'cheio', 0.00), (2, 'umido', 0.25), (3, 'adequado', 0.50), (4, 'seco', 0.75), (5, 'muito seco', null);
insert into parametro_solo (id_estacao, vigente_desde, capacidade_campo, ponto_murcha, profundidade_mm,
  fracao_gatilho, fracao_critica, chuva_minima_mm, fator_chuva_efetiva, corte_cenarios)
select id_estacao, '2026-01-01', 0.300, 0.120, 610, 0.50, 0.75, 5.00, 0.75, 0.60
from estacao where codigo = 'HYD01';
