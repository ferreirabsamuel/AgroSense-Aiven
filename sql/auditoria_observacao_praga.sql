-- Auditoria de correcoes em observacoes de pragas.
-- Execute uma vez, depois de sql/tabelas.sql, no banco agrosensea3.
-- Insercoes novas seguem iguais. Se o formulario reenviar uma observacao existente
-- e mudar quantidade/nota, os valores antigos e novos ficam registrados.
-- Se os valores forem iguais, nenhum registro de auditoria e criado.

create table if not exists auditoria_observacao_praga (
  id_auditoria bigint unsigned not null auto_increment,
  id_observacao int not null comment 'id original da observacao, mantido mesmo se ela for removida',
  alterado_em datetime(6) not null,
  valores_anteriores json not null,
  valores_novos json not null,
  primary key (id_auditoria),
  key idx_auditoria_observacao_tempo (id_observacao, alterado_em)
);

delimiter //

create trigger trg_observacao_praga_auditoria_au
after update on observacao_praga
for each row
begin
  if not (
    old.id_observacao <=> new.id_observacao
    and old.id_estacao <=> new.id_estacao
    and old.id_praga <=> new.id_praga
    and old.observado_em <=> new.observado_em
    and old.estagio <=> new.estagio
    and old.quantidade <=> new.quantidade
    and old.origem <=> new.origem
    and old.nota <=> new.nota
    and old.registrado_em <=> new.registrado_em
  ) then
    insert into auditoria_observacao_praga (
      id_observacao, alterado_em, valores_anteriores, valores_novos
    ) values (
      old.id_observacao,
      utc_timestamp(6),
      json_object(
        'id_observacao', old.id_observacao,
        'id_estacao', old.id_estacao,
        'id_praga', old.id_praga,
        'observado_em', old.observado_em,
        'estagio', old.estagio,
        'quantidade', old.quantidade,
        'origem', old.origem,
        'nota', old.nota,
        'registrado_em', old.registrado_em
      ),
      json_object(
        'id_observacao', new.id_observacao,
        'id_estacao', new.id_estacao,
        'id_praga', new.id_praga,
        'observado_em', new.observado_em,
        'estagio', new.estagio,
        'quantidade', new.quantidade,
        'origem', new.origem,
        'nota', new.nota,
        'registrado_em', new.registrado_em
      )
    );
  end if;
end//

delimiter ;
