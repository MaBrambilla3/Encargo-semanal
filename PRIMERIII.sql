--Maria Gracia Brambilla
-- usuario: pry2205_user1
-- vista de detalle de multas

create or replace view vw_detalle_multas as
select
    p.prestamoid                                as id_prestamo,
    a.nombre || ' ' || a.apaterno || ' ' || a.amaterno as nombre_alumno,
    c.descripcion                               as nombre_carrera,
    l.libroid                                   as cod_libro,
    l.precio                                    as precio_libro,
    p.fecha_termino                             as fecha_termino,
    p.fecha_entrega                             as fecha_entrega,
    (p.fecha_entrega - p.fecha_termino)        as dias_atraso,
    round(l.precio * 0.03 * (p.fecha_entrega - p.fecha_termino),0) as valor_multa,
    nvl(round(l.precio * 0.03 * (p.fecha_entrega - p.fecha_termino) * (rm.porc_rebaja_multa / 100),0),0) as valor_rebaja,
    round((l.precio * 0.03 * (p.fecha_entrega - p.fecha_termino)) -
          nvl(l.precio * 0.03 * (p.fecha_entrega - p.fecha_termino) * (rm.porc_rebaja_multa / 100),0),0) as multa_final
from prestamos p
join alumno a
    on p.alumnoid = a.alumnoid
join carrera c
    on a.carreraid = c.carreraid
join ejemplar e
    on p.ejemplarid = e.ejemplarid
join libro l
    on e.libroid = l.libroid
left join rebaja_multa rm
    on c.carreraid = rm.carreraid
where p.fecha_entrega > p.fecha_termino
  and extract(year from p.fecha_termino) = extract(year from sysdate) - 2
order by p.fecha_entrega desc;


-- indices para optimizacion de la vista

-- eliminar indices previos si existian
begin
    execute immediate 'drop index idx_prestamo_fechas';
exception when others then null;
end;
/

begin
    execute immediate 'drop index idx_prestamo_alumno';
exception when others then null;
end;
/

begin
    execute immediate 'drop index idx_prestamo_ejemplar';
exception when others then null;
end;
/

begin
    execute immediate 'drop index idx_ejemplar_libro';
exception when others then null;
end;
/

-- crear indices
create index idx_prestamo_fechas on prestamos(fecha_termino, fecha_entrega);
create index idx_prestamo_alumno on prestamos(alumnoid);
create index idx_prestamo_ejemplar on prestamos(ejemplarid);
create index idx_ejemplar_libro on ejemplar(libroid);
--///////////
-- usuario: pry2205_user2


--  borrar tabla si existe (para que no de error)
begin
    execute immediate 'drop table control_stock_libros purge';
exception
    when others then
        if sqlcode != -942 then
            raise;
        end if;
end;
/

-- crear tabla control_stock_libros 
create table control_stock_libros (
    num_correlativo number,
    id_libro number,
    nombre_libro varchar2(70),
    total_ejemplares number,
    ejemplares_en_prestamo number,
    ejemplares_disponibles number,
    porc_prestamo number(5,2),
    ind_stock_critico char(1)
);

--  insertar datos desde libros, ejemplares y prestamos
insert into control_stock_libros (
    id_libro,
    nombre_libro,
    total_ejemplares,
    ejemplares_en_prestamo,
    ejemplares_disponibles,
    porc_prestamo,
    ind_stock_critico
)
select 
    l.libroid,
    l.nombre_libro,
    count(e.ejemplarid) as total_ejemplares,
    sum(case when p.fecha_termino is null then 1 else 0 end) as ejemplares_en_prestamo,
    count(e.ejemplarid) - sum(case when p.fecha_termino is null then 1 else 0 end) as ejemplares_disponibles,
    round((sum(case when p.fecha_termino is null then 1 else 0 end)/count(e.ejemplarid))*100,2) as porc_prestamo,
    case when count(e.ejemplarid) - sum(case when p.fecha_termino is null then 1 else 0 end) > 2 then 's' else 'n' end as ind_stock_critico
from libros l
join ejemplares e on l.libroid = e.libroid
join prestamos p on e.ejemplarid = p.ejemplarid
where p.empleadoid in (190,180,150)
  and trunc(p.fecha_inicio,'mm') = add_months(trunc(sysdate,'mm'), -24)
group by l.libroid, l.nombre_libro
order by l.libroid;

--  actualizar num_correlativo usando secuencia si existe
declare
    v_correlativo number := 1;
begin
    for rec in (select id_libro from control_stock_libros order by id_libro) loop
        update control_stock_libros
        set num_correlativo = v_correlativo
        where id_libro = rec.id_libro;
        v_correlativo := v_correlativo + 1;
    end loop;
    commit;
end;
/

--  indices para optimizar consultas
create index idx_control_libro on control_stock_libros(id_libro);
create index idx_control_disponibles on control_stock_libros(ejemplares_disponibles);
create index idx_control_prestamo on control_stock_libros(ejemplares_en_prestamo);

