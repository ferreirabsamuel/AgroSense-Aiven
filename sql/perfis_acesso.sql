-- perfis de acesso do mysql (edital): 3 papeis (roles), sem nenhuma senha neste arquivo
-- rode como root, depois de tabelas.sql, views_dados.sql, procedure_rega.sql e schema.sql:
--   mysql -u root -p --default-character-set=utf8mb4 agrosensea3 < sql\perfis_acesso.sql
-- os 3 usuarios, um por papel, sao criados depois pelo criar_usuarios_mysql.py, que pede cada senha sem mostrar:
--   agrosense_adm -> agrosense_admin | agrosense_col -> agrosense_coleta | agrosense_ler -> agrosense_leitura
-- os scripts .py continuam com o usuario de hoje (root); o auth.py entra com o agrosense_adm
-- atencao: o procedure_rega.sql apaga e recria a procedure, e o mysql apaga o execute junto com ela;
--   sempre que rodar o procedure_rega.sql de novo, rode este arquivo depois (rodar duas vezes nao duplica nada)

create role if not exists agrosense_admin, agrosense_leitura, agrosense_coleta;

-- administrador: tudo no banco do projeto, inclusive usuarios e a tabela de auditoria
grant all privileges on agrosensea3.* to agrosense_admin;

-- leitura: so select nas 12 tabelas operacionais e nas 2 views; usuarios e auditoria ficam fora
grant select on agrosensea3.estacao to agrosense_leitura;
grant select on agrosensea3.sensor to agrosense_leitura;
grant select on agrosensea3.leitura_solo to agrosense_leitura;
grant select on agrosensea3.leitura_clima to agrosense_leitura;
grant select on agrosensea3.clima_diario to agrosense_leitura;
grant select on agrosensea3.previsao_quando to agrosense_leitura;
grant select on agrosensea3.previsao_dados to agrosense_leitura;
grant select on agrosensea3.estado_solo to agrosense_leitura;
grant select on agrosensea3.parametro_solo to agrosense_leitura;
grant select on agrosensea3.praga to agrosense_leitura;
grant select on agrosensea3.observacao_praga to agrosense_leitura;
grant select on agrosensea3.avaliacao to agrosense_leitura;
grant select on agrosensea3.umidade_perfil_hora to agrosense_leitura;
grant select on agrosensea3.umidade_atual to agrosense_leitura;

-- coleta: o select da leitura + gravar o que a coleta traz + rodar a regra de rega
-- sem delete e sem drop: nenhum script do projeto apaga linhas (conferido com grep em 11/11/2026)
-- a tabela avaliacao nao precisa de insert: a procedure grava com os privilegios de quem a criou (root)
grant agrosense_leitura to agrosense_coleta;
grant insert, update on agrosensea3.clima_diario to agrosense_coleta;
grant insert, update on agrosensea3.leitura_clima to agrosense_coleta;
grant insert, update on agrosensea3.leitura_solo to agrosense_coleta;
grant insert, update on agrosensea3.previsao_quando to agrosense_coleta;
grant insert, update on agrosensea3.previsao_dados to agrosense_coleta;
grant insert, update on agrosensea3.observacao_praga to agrosense_coleta;
grant execute on procedure agrosensea3.avaliar_rega to agrosense_coleta;

-- conferir, como root:
--   show grants for agrosense_admin;
--   show grants for agrosense_leitura;
--   show grants for agrosense_coleta;
--   show grants for agrosense_col@localhost using agrosense_coleta;   (depois de criar os usuarios)
