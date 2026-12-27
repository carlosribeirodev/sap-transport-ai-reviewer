*&---------------------------------------------------------------------*
*& Report Z_TRANSPORT_AI_REVIEWER
*&---------------------------------------------------------------------*
*& SAP Transport AI Reviewer - Extrator local de requests/tasks em
*& formato Markdown para revisao consultiva assistida por IA.
*&
*& Compatibilidade: SAP ECC (alvo ABAP 7.50+, validar no sistema) e SAP S/4HANA.
*& Execucao: Primeiro plano via SAP GUI (usa GUI_DOWNLOAD).
*&---------------------------------------------------------------------*
REPORT z_transport_ai_reviewer.

TYPES:
  BEGIN OF ty_req_info,
    trkorr     TYPE e070-trkorr,
    trfunction TYPE e070-trfunction,
    trstatus   TYPE e070-trstatus,
    tarsystem  TYPE e070-tarsystem,
    as4user    TYPE e070-as4user,
    as4date    TYPE e070-as4date,
    as4time    TYPE e070-as4time,
    as4text    TYPE e07t-as4text,
  END OF ty_req_info,

  BEGIN OF ty_task_info,
    parent_req TYPE e070-trkorr,
    trkorr     TYPE e070-trkorr,
    trfunction TYPE e070-trfunction,
    trstatus   TYPE e070-trstatus,
    as4user    TYPE e070-as4user,
    as4date    TYPE e070-as4date,
    as4text    TYPE e07t-as4text,
  END OF ty_task_info,

  BEGIN OF ty_obj_item,
    parent_req TYPE e070-trkorr,
    trkorr     TYPE e071-trkorr,
    pgmid      TYPE e071-pgmid,
    object     TYPE e071-object,
    obj_name   TYPE e071-obj_name,
    objfunc    TYPE e071-objfunc,
    lockflag   TYPE e071-lockflag,
    devclass   TYPE tadir-devclass,
    srcsystem  TYPE tadir-srcsystem,
    diff_supp  TYPE abap_bool,
  END OF ty_obj_item,

  BEGIN OF ty_ext_occ,
    pgmid      TYPE e071-pgmid,
    object     TYPE e071-object,
    obj_name   TYPE e071-obj_name,
    trkorr     TYPE e070-trkorr,
    parent_req TYPE e070-strkorr,
    trstatus   TYPE e070-trstatus,
    as4user    TYPE e070-as4user,
    as4date    TYPE e070-as4date,
    as4text    TYPE e07t-as4text,
  END OF ty_ext_occ,

  BEGIN OF ty_dep_ref,
    source_req  TYPE e070-trkorr,
    source_obj  TYPE string,
    target_obj  TYPE string,
    ref_type    TYPE string,
    target_reqs TYPE string,
  END OF ty_dep_ref,

  BEGIN OF ty_diff_res,
    unit_name      TYPE string,
    unit_type      TYPE string,
    status_label   TYPE string,
    before_prov    TYPE string,
    after_prov     TYPE string,
    limit_note     TYPE string,
    lines_added    TYPE i,
    lines_removed  TYPE i,
    truncated      TYPE abap_bool,
    diff_lines     TYPE STANDARD TABLE OF string WITH DEFAULT KEY,
    added_code     TYPE STANDARD TABLE OF string WITH DEFAULT KEY,
  END OF ty_diff_res.

DATA:
  gv_trkorr TYPE e070-trkorr.

SELECTION-SCREEN BEGIN OF BLOCK b_sel WITH FRAME TITLE TEXT-001.
  SELECT-OPTIONS: s_trkorr FOR gv_trkorr OBLIGATORY.
  PARAMETERS:
    p_tarsy TYPE e070-tarsystem,
    p_level TYPE char15 DEFAULT 'COMPLETA' OBLIGATORY,
    p_seq   TYPE char255,
    p_maxln TYPE i DEFAULT 400 OBLIGATORY,
    p_ext   TYPE abap_bool AS CHECKBOX DEFAULT abap_true,
    p_file  TYPE string LOWER CASE.
SELECTION-SCREEN END OF BLOCK b_sel.

*----------------------------------------------------------------------*
* CLASS lcl_diff_engine DEFINITION
*----------------------------------------------------------------------*
CLASS lcl_diff_engine DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS compute_diff
      IMPORTING
        it_before      TYPE STANDARD TABLE
        it_after       TYPE STANDARD TABLE
        iv_max_lines   TYPE i
      EXPORTING
        et_diff_lines  TYPE STANDARD TABLE
        et_added_code  TYPE STANDARD TABLE
        ev_added       TYPE i
        ev_removed     TYPE i
        ev_truncated   TYPE abap_bool.
ENDCLASS.

*----------------------------------------------------------------------*
* CLASS lcl_diff_engine IMPLEMENTATION
*----------------------------------------------------------------------*
CLASS lcl_diff_engine IMPLEMENTATION.
  METHOD compute_diff.
    DATA: lt_old       TYPE STANDARD TABLE OF string,
          lt_new       TYPE STANDARD TABLE OF string,
          lv_line      TYPE string,
          lv_old_cnt   TYPE i,
          lv_new_cnt   TYPE i,
          lv_i         TYPE i,
          lv_j         TYPE i,
          lv_old_line  TYPE string,
          lv_new_line  TYPE string,
          lv_found_old TYPE i,
          lv_found_new TYPE i,
          lv_k         TYPE i,
          lv_index     TYPE i,
          lv_out_cnt   TYPE i,
          lv_lookahead TYPE i VALUE 25.

    CLEAR: et_diff_lines, et_added_code, ev_added, ev_removed, ev_truncated.

    LOOP AT it_before INTO lv_line.
      APPEND lv_line TO lt_old.
    ENDLOOP.
    LOOP AT it_after INTO lv_line.
      APPEND lv_line TO lt_new.
    ENDLOOP.

    lv_old_cnt = lines( lt_old ).
    lv_new_cnt = lines( lt_new ).
    lv_i = 1.
    lv_j = 1.

    WHILE lv_i <= lv_old_cnt OR lv_j <= lv_new_cnt.
      IF lv_i <= lv_old_cnt AND lv_j <= lv_new_cnt.
        READ TABLE lt_old INDEX lv_i INTO lv_old_line.
        READ TABLE lt_new INDEX lv_j INTO lv_new_line.

        IF lv_old_line = lv_new_line.
          lv_i = lv_i + 1.
          lv_j = lv_j + 1.
          CONTINUE.
        ENDIF.

        " Busca sincronizacao simples dentro da janela de lookahead
        lv_found_old = 0.
        lv_found_new = 0.

        lv_k = 1.
        WHILE lv_k <= lv_lookahead AND ( lv_j + lv_k ) <= lv_new_cnt.
          lv_index = lv_j + lv_k.
          READ TABLE lt_new INDEX lv_index INTO lv_line.
          IF lv_line = lv_old_line.
            lv_found_new = lv_j + lv_k.
            EXIT.
          ENDIF.
          lv_k = lv_k + 1.
        ENDWHILE.

        lv_k = 1.
        WHILE lv_k <= lv_lookahead AND ( lv_i + lv_k ) <= lv_old_cnt.
          lv_index = lv_i + lv_k.
          READ TABLE lt_old INDEX lv_index INTO lv_line.
          IF lv_line = lv_new_line.
            lv_found_old = lv_i + lv_k.
            EXIT.
          ENDIF.
          lv_k = lv_k + 1.
        ENDWHILE.

        IF lv_found_new > 0 AND ( lv_found_old = 0 OR ( lv_found_new - lv_j ) <= ( lv_found_old - lv_i ) ).
          WHILE lv_j < lv_found_new.
            READ TABLE lt_new INDEX lv_j INTO lv_new_line.
            ev_added = ev_added + 1.
            APPEND lv_new_line TO et_added_code.
            IF lv_out_cnt < iv_max_lines.
              CONCATENATE '+ ' lv_new_line INTO lv_line RESPECTING BLANKS.
              APPEND lv_line TO et_diff_lines.
              lv_out_cnt = lv_out_cnt + 1.
            ELSE.
              ev_truncated = abap_true.
            ENDIF.
            lv_j = lv_j + 1.
          ENDWHILE.
        ELSEIF lv_found_old > 0.
          WHILE lv_i < lv_found_old.
            READ TABLE lt_old INDEX lv_i INTO lv_old_line.
            ev_removed = ev_removed + 1.
            IF lv_out_cnt < iv_max_lines.
              CONCATENATE '- ' lv_old_line INTO lv_line RESPECTING BLANKS.
              APPEND lv_line TO et_diff_lines.
              lv_out_cnt = lv_out_cnt + 1.
            ELSE.
              ev_truncated = abap_true.
            ENDIF.
            lv_i = lv_i + 1.
          ENDWHILE.
        ELSE.
          ev_removed = ev_removed + 1.
          ev_added   = ev_added + 1.
          APPEND lv_new_line TO et_added_code.
          IF lv_out_cnt < iv_max_lines.
            CONCATENATE '- ' lv_old_line INTO lv_line RESPECTING BLANKS.
            APPEND lv_line TO et_diff_lines.
            lv_out_cnt = lv_out_cnt + 1.
          ELSE.
            ev_truncated = abap_true.
          ENDIF.
          IF lv_out_cnt < iv_max_lines.
            CONCATENATE '+ ' lv_new_line INTO lv_line RESPECTING BLANKS.
            APPEND lv_line TO et_diff_lines.
            lv_out_cnt = lv_out_cnt + 1.
          ELSE.
            ev_truncated = abap_true.
          ENDIF.
          lv_i = lv_i + 1.
          lv_j = lv_j + 1.
        ENDIF.

      ELSEIF lv_i <= lv_old_cnt.
        READ TABLE lt_old INDEX lv_i INTO lv_old_line.
        ev_removed = ev_removed + 1.
        IF lv_out_cnt < iv_max_lines.
          CONCATENATE '- ' lv_old_line INTO lv_line RESPECTING BLANKS.
          APPEND lv_line TO et_diff_lines.
          lv_out_cnt = lv_out_cnt + 1.
        ELSE.
          ev_truncated = abap_true.
        ENDIF.
        lv_i = lv_i + 1.

      ELSE.
        READ TABLE lt_new INDEX lv_j INTO lv_new_line.
        ev_added = ev_added + 1.
        APPEND lv_new_line TO et_added_code.
        IF lv_out_cnt < iv_max_lines.
          CONCATENATE '+ ' lv_new_line INTO lv_line RESPECTING BLANKS.
          APPEND lv_line TO et_diff_lines.
          lv_out_cnt = lv_out_cnt + 1.
        ELSE.
          ev_truncated = abap_true.
        ENDIF.
        lv_j = lv_j + 1.
      ENDIF.
    ENDWHILE.
  ENDMETHOD.
ENDCLASS.

*----------------------------------------------------------------------*
* CLASS lcl_transport_extractor DEFINITION
*----------------------------------------------------------------------*
CLASS lcl_transport_extractor DEFINITION FINAL.
  PUBLIC SECTION.
    METHODS run.

  PRIVATE SECTION.
    DATA:
      mt_requests  TYPE STANDARD TABLE OF ty_req_info,
      mt_tasks     TYPE STANDARD TABLE OF ty_task_info,
      mt_objects   TYPE STANDARD TABLE OF ty_obj_item,
      mt_ext_occ   TYPE STANDARD TABLE OF ty_ext_occ,
      mt_deps      TYPE STANDARD TABLE OF ty_dep_ref,
      mt_warnings  TYPE STANDARD TABLE OF string,
      mt_md        TYPE STANDARD TABLE OF string,
      mv_level     TYPE string.

    METHODS resolve_requests_and_tasks.
    METHODS load_objects.
    METHODS load_external_occurrences.
    METHODS extract_object_diffs
      IMPORTING
        is_obj    TYPE ty_obj_item
      EXPORTING
        et_diffs  TYPE STANDARD TABLE.
    METHODS read_vrsd_and_diff
      IMPORTING
        iv_vrs_type  TYPE vrsd-objtype
        iv_vrs_name  TYPE vrsd-objname
        iv_prog_name TYPE sy-repid
        iv_req       TYPE e070-trkorr
        iv_task      TYPE e070-trkorr
      RETURNING
        VALUE(rs_res) TYPE ty_diff_res.
    METHODS collect_dependencies
      IMPORTING
        is_obj        TYPE ty_obj_item
        it_added_code TYPE STANDARD TABLE.
    METHODS build_markdown.
    METHODS download_markdown RETURNING VALUE(rv_saved) TYPE abap_bool.
    METHODS is_diff_supported
      IMPORTING
        iv_pgmid          TYPE e071-pgmid
        iv_object         TYPE e071-object
      RETURNING
        VALUE(rv_support) TYPE abap_bool.
    METHODS get_status_text
      IMPORTING
        iv_status      TYPE e070-trstatus
      RETURNING
        VALUE(rv_text) TYPE string.
    METHODS get_func_text
      IMPORTING
        iv_func        TYPE e070-trfunction
      RETURNING
        VALUE(rv_text) TYPE string.
    METHODS append_md
      IMPORTING
        iv_line TYPE string.
    METHODS escape_md
      IMPORTING
        iv_text       TYPE any
      RETURNING
        VALUE(rv_out) TYPE string.
ENDCLASS.

*----------------------------------------------------------------------*
* CLASS lcl_transport_extractor IMPLEMENTATION
*----------------------------------------------------------------------*
CLASS lcl_transport_extractor IMPLEMENTATION.

  METHOD run.
    DATA lv_msg TYPE string.

    IF sy-batch = abap_true.
      MESSAGE 'Execucao em background nao suportada: GUI_DOWNLOAD requer SAP GUI em primeiro plano.' TYPE 'I' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    mv_level = p_level.
    TRANSLATE mv_level TO UPPER CASE.
    IF mv_level <> 'BASICA' AND mv_level <> 'INTERMEDIARIA' AND mv_level <> 'COMPLETA'.
      MESSAGE 'Nivel de exportacao invalido.' TYPE 'E'.
    ENDIF.

    IF p_maxln <= 0.
      MESSAGE 'Informe um limite positivo de linhas.' TYPE 'E'.
    ENDIF.
    AUTHORITY-CHECK OBJECT 'S_TRANSPRT' ID 'ACTVT' FIELD '03' ID 'TTYPE' FIELD '*'.
    IF sy-subrc <> 0.
      MESSAGE 'Sem autorizacao para consulta de transportes.' TYPE 'E'.
    ENDIF.
    resolve_requests_and_tasks( ).
    IF mt_requests IS INITIAL.
      MESSAGE 'Nenhuma request valida encontrada para os criterios informados.' TYPE 'I' DISPLAY LIKE 'W'.
      RETURN.
    ENDIF.

    load_objects( ).

    IF mv_level = 'COMPLETA' AND p_ext = abap_true.
      load_external_occurrences( ).
    ENDIF.

    build_markdown( ).
    CHECK download_markdown( ) = abap_true.

    lv_msg = |Exportacao concluida: { lines( mt_requests ) } request(s), { lines( mt_objects ) } objeto(s).|.
    MESSAGE lv_msg TYPE 'S'.
  ENDMETHOD.

  METHOD resolve_requests_and_tasks.
    DATA: lt_e070_sel TYPE STANDARD TABLE OF e070,
          ls_e070     TYPE e070,
          lt_parent   TYPE STANDARD TABLE OF e070-trkorr,
          lv_parent   TYPE e070-trkorr,
          lt_e070_req TYPE STANDARD TABLE OF e070,
          lt_e070_tsk TYPE STANDARD TABLE OF e070,
          ls_req      TYPE ty_req_info,
          ls_task     TYPE ty_task_info,
          lt_e07t     TYPE STANDARD TABLE OF e07t,
          ls_e07t     TYPE e07t,
          lt_all_korr TYPE STANDARD TABLE OF e070-trkorr.

    SELECT * FROM e070
      INTO TABLE lt_e070_sel
      WHERE trkorr IN s_trkorr.

    LOOP AT s_trkorr INTO DATA(ls_range) WHERE sign = 'I' AND option = 'EQ'.
      READ TABLE lt_e070_sel WITH KEY trkorr = ls_range-low TRANSPORTING NO FIELDS.
      IF sy-subrc <> 0.
        APPEND |Request/task { ls_range-low } ausente da selecao efetiva.| TO mt_warnings.
      ENDIF.
    ENDLOOP.
    IF lt_e070_sel IS INITIAL.
      RETURN.
    ENDIF.

    LOOP AT lt_e070_sel INTO ls_e070.
      IF ls_e070-strkorr IS INITIAL.
        lv_parent = ls_e070-trkorr.
      ELSE.
        lv_parent = ls_e070-strkorr.
      ENDIF.
      APPEND lv_parent TO lt_parent.
    ENDLOOP.

    SORT lt_parent.
    DELETE ADJACENT DUPLICATES FROM lt_parent.

    SELECT * FROM e070
      INTO TABLE lt_e070_req
      FOR ALL ENTRIES IN lt_parent
      WHERE trkorr = lt_parent-table_line.

    SELECT * FROM e070
      INTO TABLE lt_e070_tsk
      FOR ALL ENTRIES IN lt_parent
      WHERE strkorr = lt_parent-table_line.

    LOOP AT lt_e070_req INTO ls_e070.
      APPEND ls_e070-trkorr TO lt_all_korr.
    ENDLOOP.
    LOOP AT lt_e070_tsk INTO ls_e070.
      APPEND ls_e070-trkorr TO lt_all_korr.
    ENDLOOP.

    IF lt_all_korr IS NOT INITIAL.
      SELECT * FROM e07t
        INTO TABLE lt_e07t
        FOR ALL ENTRIES IN lt_all_korr
        WHERE trkorr = lt_all_korr-table_line.
    ENDIF.

    LOOP AT lt_e070_req INTO ls_e070.
      CLEAR ls_req.
      ls_req-trkorr     = ls_e070-trkorr.
      ls_req-trfunction = ls_e070-trfunction.
      ls_req-trstatus   = ls_e070-trstatus.
      ls_req-tarsystem  = ls_e070-tarsystem.
      ls_req-as4user    = ls_e070-as4user.
      ls_req-as4date    = ls_e070-as4date.
      ls_req-as4time    = ls_e070-as4time.

      READ TABLE lt_e07t INTO ls_e07t WITH KEY trkorr = ls_e070-trkorr langu = sy-langu.
      IF sy-subrc <> 0.
        READ TABLE lt_e07t INTO ls_e07t WITH KEY trkorr = ls_e070-trkorr.
      ENDIF.
      IF sy-subrc = 0.
        ls_req-as4text = ls_e07t-as4text.
      ENDIF.
      APPEND ls_req TO mt_requests.
    ENDLOOP.

    SORT mt_requests BY trkorr.

    LOOP AT lt_e070_tsk INTO ls_e070.
      CLEAR ls_task.
      ls_task-parent_req = ls_e070-strkorr.
      ls_task-trkorr     = ls_e070-trkorr.
      ls_task-trfunction = ls_e070-trfunction.
      ls_task-trstatus   = ls_e070-trstatus.
      ls_task-as4user    = ls_e070-as4user.
      ls_task-as4date    = ls_e070-as4date.

      READ TABLE lt_e07t INTO ls_e07t WITH KEY trkorr = ls_e070-trkorr langu = sy-langu.
      IF sy-subrc <> 0.
        READ TABLE lt_e07t INTO ls_e07t WITH KEY trkorr = ls_e070-trkorr.
      ENDIF.
      IF sy-subrc = 0.
        ls_task-as4text = ls_e07t-as4text.
      ENDIF.
      APPEND ls_task TO mt_tasks.
    ENDLOOP.

    SORT mt_tasks BY parent_req trkorr.
  ENDMETHOD.

  METHOD load_objects.
    DATA: lt_korr  TYPE STANDARD TABLE OF e070-trkorr,
          ls_req   TYPE ty_req_info,
          ls_task  TYPE ty_task_info,
          lt_e071  TYPE STANDARD TABLE OF e071,
          ls_e071  TYPE e071,
          ls_obj   TYPE ty_obj_item,
          ls_tadir TYPE tadir.

    LOOP AT mt_requests INTO ls_req.
      APPEND ls_req-trkorr TO lt_korr.
    ENDLOOP.
    LOOP AT mt_tasks INTO ls_task.
      APPEND ls_task-trkorr TO lt_korr.
    ENDLOOP.

    IF lt_korr IS INITIAL.
      RETURN.
    ENDIF.

    SELECT * FROM e071
      INTO TABLE lt_e071
      FOR ALL ENTRIES IN lt_korr
      WHERE trkorr = lt_korr-table_line.

    LOOP AT lt_e071 INTO ls_e071.
      CLEAR ls_obj.
      ls_obj-trkorr   = ls_e071-trkorr.
      ls_obj-pgmid    = ls_e071-pgmid.
      ls_obj-object   = ls_e071-object.
      ls_obj-obj_name = ls_e071-obj_name.
      ls_obj-objfunc  = ls_e071-objfunc.
      ls_obj-lockflag = ls_e071-lockflag.

      READ TABLE mt_requests INTO ls_req WITH KEY trkorr = ls_e071-trkorr.
      IF sy-subrc = 0.
        ls_obj-parent_req = ls_req-trkorr.
      ELSE.
        READ TABLE mt_tasks INTO ls_task WITH KEY trkorr = ls_e071-trkorr.
        IF sy-subrc = 0.
          ls_obj-parent_req = ls_task-parent_req.
        ELSE.
          ls_obj-parent_req = ls_e071-trkorr.
        ENDIF.
      ENDIF.

      SELECT SINGLE * FROM tadir INTO ls_tadir
        WHERE pgmid    = ls_e071-pgmid
          AND object   = ls_e071-object
          AND obj_name = ls_e071-obj_name.
      IF sy-subrc = 0.
        ls_obj-devclass  = ls_tadir-devclass.
        ls_obj-srcsystem = ls_tadir-srcsystem.
      ENDIF.

      ls_obj-diff_supp = is_diff_supported( iv_pgmid = ls_obj-pgmid iv_object = ls_obj-object ).
      APPEND ls_obj TO mt_objects.
    ENDLOOP.

    SORT mt_objects BY parent_req pgmid object obj_name trkorr.
  ENDMETHOD.

  METHOD load_external_occurrences.
    DATA: ls_obj       TYPE ty_obj_item,
          lt_e071_ext  TYPE STANDARD TABLE OF e071,
          ls_e071_ext  TYPE e071,
          lt_ext_korr  TYPE STANDARD TABLE OF e070-trkorr,
          lt_e070_ext  TYPE STANDARD TABLE OF e070,
          lt_e07t_ext  TYPE STANDARD TABLE OF e07t,
          ls_e070      TYPE e070,
          ls_e07t      TYPE e07t,
          ls_ext       TYPE ty_ext_occ,
          lv_skip      TYPE abap_bool,
          ls_req       TYPE ty_req_info,
          ls_task      TYPE ty_task_info,
          lt_seen_objs TYPE STANDARD TABLE OF ty_obj_item.

    IF mt_objects IS INITIAL.
      RETURN.
    ENDIF.

    lt_seen_objs = mt_objects.
    SORT lt_seen_objs BY pgmid object obj_name.
    DELETE ADJACENT DUPLICATES FROM lt_seen_objs COMPARING pgmid object obj_name.

    SELECT * FROM e071
      INTO TABLE lt_e071_ext
      FOR ALL ENTRIES IN lt_seen_objs
      WHERE pgmid    = lt_seen_objs-pgmid
        AND object   = lt_seen_objs-object
        AND obj_name = lt_seen_objs-obj_name.

    LOOP AT lt_e071_ext INTO ls_e071_ext.
      lv_skip = abap_false.
      READ TABLE mt_requests INTO ls_req WITH KEY trkorr = ls_e071_ext-trkorr.
      IF sy-subrc = 0.
        lv_skip = abap_true.
      ENDIF.
      IF lv_skip = abap_false.
        READ TABLE mt_tasks INTO ls_task WITH KEY trkorr = ls_e071_ext-trkorr.
        IF sy-subrc = 0.
          lv_skip = abap_true.
        ENDIF.
      ENDIF.
      IF lv_skip = abap_false.
        APPEND ls_e071_ext-trkorr TO lt_ext_korr.
      ENDIF.
    ENDLOOP.

    IF lt_ext_korr IS INITIAL.
      RETURN.
    ENDIF.

    SORT lt_ext_korr.
    DELETE ADJACENT DUPLICATES FROM lt_ext_korr.

    SELECT * FROM e070
      INTO TABLE lt_e070_ext
      FOR ALL ENTRIES IN lt_ext_korr
      WHERE trkorr = lt_ext_korr-table_line.

    SELECT * FROM e07t
      INTO TABLE lt_e07t_ext
      FOR ALL ENTRIES IN lt_ext_korr
      WHERE trkorr = lt_ext_korr-table_line.

    LOOP AT lt_e071_ext INTO ls_e071_ext.
      READ TABLE lt_e070_ext INTO ls_e070 WITH KEY trkorr = ls_e071_ext-trkorr.
      IF sy-subrc <> 0.
        CONTINUE.
      ENDIF.

      " Ignora tasks cujo pai ja esta no lote selecionado
      IF ls_e070-strkorr IS NOT INITIAL.
        READ TABLE mt_requests INTO ls_req WITH KEY trkorr = ls_e070-strkorr.
        IF sy-subrc = 0.
          CONTINUE.
        ENDIF.
      ENDIF.

      CLEAR ls_ext.
      ls_ext-pgmid      = ls_e071_ext-pgmid.
      ls_ext-object     = ls_e071_ext-object.
      ls_ext-obj_name   = ls_e071_ext-obj_name.
      ls_ext-trkorr     = ls_e070-trkorr.
      ls_ext-parent_req = ls_e070-strkorr.
      ls_ext-trstatus   = ls_e070-trstatus.
      ls_ext-as4user    = ls_e070-as4user.
      ls_ext-as4date    = ls_e070-as4date.

      READ TABLE lt_e07t_ext INTO ls_e07t WITH KEY trkorr = ls_e070-trkorr langu = sy-langu.
      IF sy-subrc <> 0.
        READ TABLE lt_e07t_ext INTO ls_e07t WITH KEY trkorr = ls_e070-trkorr.
      ENDIF.
      IF sy-subrc = 0.
        ls_ext-as4text = ls_e07t-as4text.
      ENDIF.

      APPEND ls_ext TO mt_ext_occ.
    ENDLOOP.

    SORT mt_ext_occ BY pgmid object obj_name as4date DESCENDING trkorr.
    DELETE ADJACENT DUPLICATES FROM mt_ext_occ COMPARING pgmid object obj_name trkorr.
  ENDMETHOD.

  METHOD extract_object_diffs.
    DATA: ls_diff      TYPE ty_diff_res,
          lv_vrs_type  TYPE vrsd-objtype,
          lv_vrs_name  TYPE vrsd-objname,
          lv_prog_name TYPE sy-repid,
          lv_pattern   TYPE string,
          lt_reposrc   TYPE STANDARD TABLE OF reposrc-progname,
          lv_inc_name  TYPE reposrc-progname,
          lv_suffix    TYPE string,
          lv_len       TYPE i,
          lv_cls_pad   TYPE char30.

    CLEAR et_diffs.

    IF is_obj-diff_supp = abap_false.
      CLEAR ls_diff.
      ls_diff-unit_name    = is_obj-obj_name.
      ls_diff-unit_type    = |{ is_obj-pgmid } { is_obj-object }|.
      ls_diff-status_label = 'Nao suportado para diff no MVP'.
      ls_diff-before_prov  = 'Nao aplicavel'.
      ls_diff-after_prov   = 'Nao aplicavel'.
      ls_diff-limit_note   = 'Objeto listado apenas no inventario (ex.: DDIC, customizing ou repositorio nao textual). Confirmar impacto manualmente no SAP.'.
      APPEND ls_diff TO et_diffs.
      RETURN.
    ENDIF.

    AUTHORITY-CHECK OBJECT 'S_DEVELOP'
      ID 'DEVCLASS' FIELD is_obj-devclass
      ID 'OBJTYPE' FIELD is_obj-object
      ID 'OBJNAME' FIELD is_obj-obj_name
      ID 'P_GROUP' DUMMY
      ID 'ACTVT' FIELD '03'.
    IF sy-subrc <> 0.
      ls_diff-unit_name = is_obj-obj_name.
      ls_diff-status_label = 'Inconclusiva'.
      ls_diff-limit_note = 'Sem autorizacao para consultar o codigo.'.
      APPEND ls_diff TO et_diffs.
      RETURN.
    ENDIF.

    IF ( is_obj-pgmid = 'R3TR' AND is_obj-object = 'PROG' ) OR
       ( is_obj-pgmid = 'LIMU' AND is_obj-object = 'REPS' ).
      lv_vrs_type  = 'REPS'.
      lv_vrs_name  = is_obj-obj_name.
      lv_prog_name = is_obj-obj_name.
      ls_diff = read_vrsd_and_diff(
        iv_vrs_type  = lv_vrs_type
        iv_vrs_name  = lv_vrs_name
        iv_prog_name = lv_prog_name
        iv_req       = is_obj-parent_req
        iv_task      = is_obj-trkorr ).
      APPEND ls_diff TO et_diffs.
      collect_dependencies( is_obj = is_obj it_added_code = ls_diff-added_code ).

    ELSEIF is_obj-pgmid = 'LIMU' AND
           ( is_obj-object = 'METH' OR is_obj-object = 'CPUB' OR
             is_obj-object = 'CPRI' OR is_obj-object = 'CPRO' OR is_obj-object = 'CLSD' ).
      lv_vrs_type  = is_obj-object.
      lv_vrs_name  = is_obj-obj_name.
      lv_prog_name = is_obj-obj_name.
      ls_diff = read_vrsd_and_diff(
        iv_vrs_type  = lv_vrs_type
        iv_vrs_name  = lv_vrs_name
        iv_prog_name = lv_prog_name
        iv_req       = is_obj-parent_req
        iv_task      = is_obj-trkorr ).
      APPEND ls_diff TO et_diffs.
      collect_dependencies( is_obj = is_obj it_added_code = ls_diff-added_code ).

    ELSEIF is_obj-pgmid = 'R3TR' AND is_obj-object = 'CLAS'.
      lv_cls_pad = is_obj-obj_name.
      OVERLAY lv_cls_pad WITH '=============================='.
      lv_pattern = lv_cls_pad.
      REPLACE ALL OCCURRENCES OF '_' IN lv_pattern WITH '#_'.
      CONCATENATE lv_pattern '%' INTO lv_pattern.

      SELECT progname FROM reposrc
        INTO TABLE lt_reposrc
        WHERE progname LIKE lv_pattern ESCAPE '#'
          AND r3state = 'A'.

      IF lt_reposrc IS INITIAL.
        CLEAR ls_diff.
        ls_diff-unit_name    = is_obj-obj_name.
        ls_diff-unit_type    = 'R3TR CLAS'.
        ls_diff-status_label = 'Inconclusiva'.
        ls_diff-before_prov  = 'Indisponivel'.
        ls_diff-after_prov   = 'Nenhum include ativo encontrado em REPOSRC'.
        ls_diff-limit_note   = 'Verificar classe manualmente na SE24/ADT.'.
        APPEND ls_diff TO et_diffs.
      ELSE.
        SORT lt_reposrc.
        LOOP AT lt_reposrc INTO lv_inc_name.
          lv_len = strlen( lv_inc_name ).
          IF lv_len < 32.
            CONTINUE.
          ENDIF.
          lv_suffix = lv_inc_name+30(2).
          CASE lv_suffix.
            WHEN 'CU'. lv_vrs_type = 'CPUB'.
            WHEN 'CI'. lv_vrs_type = 'CPRI'.
            WHEN 'CO'. lv_vrs_type = 'CPRO'.
            WHEN 'CM'. lv_vrs_type = 'METH'.
            WHEN OTHERS. CONTINUE.
          ENDCASE.

          lv_vrs_name  = lv_inc_name.
          lv_prog_name = lv_inc_name.
          ls_diff = read_vrsd_and_diff(
            iv_vrs_type  = lv_vrs_type
            iv_vrs_name  = lv_vrs_name
            iv_prog_name = lv_prog_name
            iv_req       = is_obj-parent_req
            iv_task      = is_obj-trkorr ).
          " Para R3TR CLAS, inclui apenas secoes com alteracao ou sem versao anterior clara
          IF ls_diff-lines_added > 0 OR ls_diff-lines_removed > 0 OR ls_diff-status_label = 'Inconclusiva'.
            APPEND ls_diff TO et_diffs.
            collect_dependencies( is_obj = is_obj it_added_code = ls_diff-added_code ).
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD read_vrsd_and_diff.
    DATA: lt_vrsd      TYPE STANDARD TABLE OF vrsd,
          ls_vrsd      TYPE vrsd,
          ls_vrsd_cur  TYPE vrsd,
          ls_vrsd_prev TYPE vrsd,
          lv_found_cur TYPE abap_bool,
          lt_before    TYPE STANDARD TABLE OF abaptxt255,
          lt_after     TYPE STANDARD TABLE OF abaptxt255,
          lt_trdir     TYPE STANDARD TABLE OF trdir,
          lv_rc        TYPE sy-subrc.

    CLEAR rs_res.
    rs_res-unit_name = iv_prog_name.
    rs_res-unit_type = iv_vrs_type.

    SELECT * FROM vrsd
      INTO TABLE lt_vrsd
      WHERE objtype = iv_vrs_type
        AND objname = iv_vrs_name
      ORDER BY versno DESCENDING.

    DELETE lt_vrsd WHERE versno = '00000'.
    LOOP AT lt_vrsd INTO ls_vrsd.
      IF ls_vrsd-korrnum = iv_req OR ls_vrsd-korrnum = iv_task.
        IF lv_found_cur = abap_false.
          ls_vrsd_cur = ls_vrsd.
        ENDIF.
        lv_found_cur = abap_true.
        CONTINUE.
      ENDIF.
      IF lv_found_cur = abap_true AND ls_vrsd-versno <> '00000'.
        ls_vrsd_prev = ls_vrsd.
        EXIT.
      ENDIF.
    ENDLOOP.

    IF lv_found_cur = abap_false.
      " Request pode estar modificavel: pega a versao ativa atual e a ultima versao historica do VRSD
      READ REPORT iv_prog_name INTO lt_after STATE 'A'.
      IF sy-subrc = 0.
        rs_res-after_prov = |Versao ativa atual em { sy-sysid } (REPOSRC; pode incluir alteracoes posteriores)|.
      ELSE.
        rs_res-status_label = 'Inconclusiva'.
        rs_res-after_prov   = 'Codigo ativo nao encontrado em REPOSRC'.
        rs_res-before_prov  = 'Indisponivel'.
        rs_res-limit_note   = 'Objeto ausente ou inativo no sistema de origem. Confirmar na SE80/SE38/SE24.'.
        RETURN.
      ENDIF.

      READ TABLE lt_vrsd INTO ls_vrsd_prev INDEX 1.
      IF sy-subrc = 0.
        CALL FUNCTION 'SVRS_GET_REPS_FROM_OBJECT'
          EXPORTING
            object_name = iv_vrs_name
            object_type = iv_vrs_type
            versno      = ls_vrsd_prev-versno
          TABLES
            repos_tab   = lt_before
            trdir_tab   = lt_trdir
          EXCEPTIONS
            no_version  = 1
            OTHERS      = 2.
        IF sy-subrc = 0.
          rs_res-before_prov = |VRSD versno { ls_vrsd_prev-versno } (request { ls_vrsd_prev-korrnum }; pode diferir de PRD)|.
          rs_res-status_label = 'Comparado (com ressalvas)'.
        ELSE.
          rs_res-before_prov  = |Falha ao ler VRSD versno { ls_vrsd_prev-versno }|.
          rs_res-status_label = 'Inconclusiva'.
          rs_res-limit_note   = 'Nao foi possivel recuperar a versao anterior no VRSD.'.
          RETURN.
        ENDIF.
      ELSE.
        rs_res-before_prov  = 'Nenhuma versao anterior encontrada no VRSD (objeto novo ou sem historico)'.
        rs_res-status_label = 'Inconclusiva'.
        rs_res-limit_note   = 'Sem versao base no VRSD. Confirmar se o objeto ja existe no destino.'.
      ENDIF.
    ELSE.
      CALL FUNCTION 'SVRS_GET_REPS_FROM_OBJECT'
        EXPORTING
          object_name = iv_vrs_name
          object_type = iv_vrs_type
          versno      = ls_vrsd_cur-versno
        TABLES
          repos_tab   = lt_after
          trdir_tab   = lt_trdir
        EXCEPTIONS
          no_version  = 1
          OTHERS      = 2.
      lv_rc = sy-subrc.
      IF lv_rc <> 0.
        READ REPORT iv_prog_name INTO lt_after STATE 'A'.
        IF sy-subrc <> 0.
          rs_res-status_label = 'Inconclusiva'.
          rs_res-limit_note = 'Versao historica e codigo ativo indisponiveis.'.
          RETURN.
        ENDIF.
        rs_res-after_prov = |Versao ativa atual (fallback; VRSD { ls_vrsd_cur-versno } indisponivel)|.
      ELSE.
        rs_res-after_prov = |VRSD versno { ls_vrsd_cur-versno } (request { ls_vrsd_cur-korrnum })|.
      ENDIF.

      IF ls_vrsd_prev IS NOT INITIAL.
        CALL FUNCTION 'SVRS_GET_REPS_FROM_OBJECT'
          EXPORTING
            object_name = iv_vrs_name
            object_type = iv_vrs_type
            versno      = ls_vrsd_prev-versno
          TABLES
            repos_tab   = lt_before
            trdir_tab   = lt_trdir
          EXCEPTIONS
            no_version  = 1
            OTHERS      = 2.
        IF sy-subrc = 0.
          rs_res-before_prov  = |VRSD versno { ls_vrsd_prev-versno } (request { ls_vrsd_prev-korrnum }; pode diferir de PRD)|.
          rs_res-status_label = 'Comparado'.
        ELSE.
          rs_res-before_prov  = 'Falha ao ler versao anterior no VRSD'.
          rs_res-status_label = 'Inconclusiva'.
          RETURN.
        ENDIF.
      ELSE.
        rs_res-before_prov  = 'Nenhuma versao anterior no VRSD (possivel criacao inicial)'.
        rs_res-status_label = 'Novo objeto / sem base anterior'.
      ENDIF.
    ENDIF.

    lcl_diff_engine=>compute_diff(
      EXPORTING
        it_before     = lt_before
        it_after      = lt_after
        iv_max_lines  = p_maxln
      IMPORTING
        et_diff_lines = rs_res-diff_lines
        et_added_code = rs_res-added_code
        ev_added      = rs_res-lines_added
        ev_removed    = rs_res-lines_removed
        ev_truncated  = rs_res-truncated ).

    IF rs_res-truncated = abap_true.
      rs_res-limit_note = |Diff truncado em { p_maxln } linhas conforme parametro P_MAXLN.|.
    ENDIF.
  ENDMETHOD.

  METHOD collect_dependencies.
    DATA: lv_code     TYPE string,
          lv_upper    TYPE string,
          ls_other    TYPE ty_obj_item,
          ls_dep      TYPE ty_dep_ref,
          lv_needle   TYPE string,
          lv_seen_tgt TYPE string.

    IF it_added_code IS INITIAL.
      RETURN.
    ENDIF.

    LOOP AT it_added_code INTO lv_code.
      lv_upper = lv_code.
      SHIFT lv_upper LEFT DELETING LEADING space.
      IF lv_upper IS NOT INITIAL.
        IF lv_upper(1) = '*' OR lv_upper(1) = '"'.
          CONTINUE.
        ENDIF.
      ENDIF.
      TRANSLATE lv_upper TO UPPER CASE.

      LOOP AT mt_objects INTO ls_other WHERE parent_req <> is_obj-parent_req.
        lv_needle = ls_other-obj_name.
        CONDENSE lv_needle.
        IF lv_needle IS INITIAL OR strlen( lv_needle ) < 4.
          CONTINUE.
        ENDIF.

        IF lv_upper CS lv_needle.
          CLEAR ls_dep.
          ls_dep-source_req  = is_obj-parent_req.
          ls_dep-source_obj  = |{ is_obj-pgmid } { is_obj-object } { is_obj-obj_name }|.
          ls_dep-target_obj  = |{ ls_other-pgmid } { ls_other-object } { ls_other-obj_name }|.
          ls_dep-ref_type    = 'Referencia textual no diff (+)'.
          ls_dep-target_reqs = ls_other-parent_req.
          CONCATENATE ls_dep-source_req ls_dep-target_obj ls_dep-target_reqs INTO lv_seen_tgt SEPARATED BY '|'.
          READ TABLE mt_deps WITH KEY source_req = ls_dep-source_req
                                      target_obj = ls_dep-target_obj
                                      target_reqs = ls_dep-target_reqs
                             TRANSPORTING NO FIELDS.
          IF sy-subrc <> 0.
            APPEND ls_dep TO mt_deps.
          ENDIF.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD build_markdown.
    DATA: ls_req      TYPE ty_req_info,
          ls_task     TYPE ty_task_info,
          ls_obj      TYPE ty_obj_item,
          lt_diffs    TYPE STANDARD TABLE OF ty_diff_res,
          ls_diff     TYPE ty_diff_res,
          lv_line     TYPE string,
          lv_target   TYPE string,
          lv_date_str TYPE string,
          lv_time_str TYPE string,
          lt_shared   TYPE STANDARD TABLE OF ty_obj_item,
          ls_ext      TYPE ty_ext_occ,
          ls_dep      TYPE ty_dep_ref,
          lv_cnt      TYPE i,
          lv_reqs_str TYPE string.

    CLEAR mt_md.

    lv_date_str = |{ sy-datum DATE = ISO }|.
    lv_time_str = |{ sy-uzeit TIME = ISO }|.

    IF p_tarsy IS NOT INITIAL.
      lv_target = p_tarsy.
    ELSE.
      READ TABLE mt_requests INTO ls_req INDEX 1.
      IF sy-subrc = 0 AND ls_req-tarsystem IS NOT INITIAL.
        lv_target = ls_req-tarsystem.
      ELSE.
        lv_target = 'Nao informado'.
      ENDIF.
    ENDIF.

    LOOP AT mt_requests INTO ls_req.
      IF lv_reqs_str IS INITIAL.
        lv_reqs_str = ls_req-trkorr.
      ELSE.
        CONCATENATE lv_reqs_str ', ' ls_req-trkorr INTO lv_reqs_str.
      ENDIF.
    ENDLOOP.

    append_md( '# Exportacao de Transportes SAP para Revisao' ).
    append_md( '' ).
    append_md( '## Cabecalho do Lote' ).
    append_md( '' ).
    append_md( |- **Data da extracao**: { lv_date_str } { lv_time_str }| ).
    append_md( |- **Sistema de origem**: { sy-sysid } (Mandante { sy-mandt })| ).
    append_md( |- **Sistema de destino**: { lv_target }| ).
    append_md( |- **Nivel de exportacao**: { mv_level }| ).
    append_md( |- **Limite de linhas por diff**: { p_maxln }| ).
    append_md( |- **Requests selecionadas ({ lines( mt_requests ) })**: { lv_reqs_str }| ).
    IF p_seq IS NOT INITIAL.
      append_md( |- **Sequencia prevista informada**: { p_seq }| ).
    ENDIF.
    append_md( '' ).

    IF mt_warnings IS NOT INITIAL.
      append_md( '### Avisos e Falhas de Leitura' ).
      append_md( '' ).
      LOOP AT mt_warnings INTO lv_line.
        append_md( |- { lv_line }| ).
      ENDLOOP.
      append_md( '' ).
    ENDIF.

    append_md( '## Requests e Inventario' ).
    append_md( '' ).

    LOOP AT mt_requests INTO ls_req.
      append_md( |### Request { ls_req-trkorr }| ).
      append_md( '' ).
      append_md( |- **Descricao**: { escape_md( ls_req-as4text ) }| ).
      append_md( |- **Tipo**: { get_func_text( ls_req-trfunction ) }| ).
      append_md( |- **Status**: { get_status_text( ls_req-trstatus ) }| ).
      append_md( |- **Responsavel**: { ls_req-as4user }| ).
      append_md( |- **Destino configurado**: { ls_req-tarsystem }| ).
      append_md( '' ).

      append_md( '#### Tasks' ).
      append_md( '' ).
      lv_cnt = 0.
      LOOP AT mt_tasks INTO ls_task WHERE parent_req = ls_req-trkorr.
        lv_cnt = lv_cnt + 1.
        append_md( |- `{ ls_task-trkorr }` ({ get_status_text( ls_task-trstatus ) }) - { ls_task-as4user }: { escape_md( ls_task-as4text ) }| ).
      ENDLOOP.
      IF lv_cnt = 0.
        append_md( '- Nenhuma task vinculada.' ).
      ENDIF.
      append_md( '' ).

      append_md( '#### Inventario de Objetos' ).
      append_md( '' ).
      append_md( '| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |' ).
      append_md( '|---|---|---|---|---|---|' ).
      LOOP AT mt_objects INTO ls_obj WHERE parent_req = ls_req-trkorr.
        IF ls_obj-diff_supp = abap_true.
          lv_line = 'Sim'.
        ELSE.
          lv_line = 'Nao (somente inventario)'.
        ENDIF.
        append_md( |\| { ls_obj-trkorr } \| { ls_obj-pgmid } \| { ls_obj-object } \| { ls_obj-obj_name } \| { ls_obj-devclass } \| { lv_line } \|| ).
      ENDLOOP.
      append_md( '' ).

      IF mv_level = 'INTERMEDIARIA' OR mv_level = 'COMPLETA'.
        append_md( '#### Objetos e Diffs' ).
        append_md( '' ).
        LOOP AT mt_objects INTO ls_obj WHERE parent_req = ls_req-trkorr.
          extract_object_diffs( EXPORTING is_obj = ls_obj IMPORTING et_diffs = lt_diffs ).
          LOOP AT lt_diffs INTO ls_diff.
            append_md( |##### { ls_obj-pgmid } { ls_obj-object } `{ ls_obj-obj_name }` ({ ls_diff-unit_type }: `{ ls_diff-unit_name }`)| ).
            append_md( '' ).
            append_md( |- **Status da comparacao**: { ls_diff-status_label }| ).
            append_md( |- **Versao anterior (antes)**: { ls_diff-before_prov }| ).
            append_md( |- **Versao analisada (depois)**: { ls_diff-after_prov }| ).
            append_md( |- **Resumo**: +{ ls_diff-lines_added } / -{ ls_diff-lines_removed } linhas| ).
            IF ls_diff-limit_note IS NOT INITIAL.
              append_md( |- **Limites / Observacoes**: { ls_diff-limit_note }| ).
            ENDIF.
            append_md( '' ).

            IF ls_diff-diff_lines IS NOT INITIAL.
              append_md( '```diff' ).
              LOOP AT ls_diff-diff_lines INTO lv_line.
                append_md( lv_line ).
              ENDLOOP.
              append_md( '```' ).
              append_md( '' ).
            ENDIF.
          ENDLOOP.
        ENDLOOP.
      ENDIF.
    ENDLOOP.

    append_md( '## Visao da Janela' ).
    append_md( '' ).

    append_md( '### Objetos em Comum no Lote (Possiveis Sobrescritas)' ).
    append_md( '' ).
    lt_shared = mt_objects.
    SORT lt_shared BY pgmid object obj_name parent_req.
    DELETE ADJACENT DUPLICATES FROM lt_shared COMPARING pgmid object obj_name parent_req.

    DATA: lv_prev_key TYPE string,
          lv_cur_key  TYPE string,
          lv_reqs_acc TYPE string,
          lv_shared_n TYPE i,
          lv_has_sh   TYPE abap_bool.

    LOOP AT lt_shared INTO ls_obj.
      lv_cur_key = |{ ls_obj-pgmid } { ls_obj-object } { ls_obj-obj_name }|.
      IF lv_cur_key = lv_prev_key.
        lv_shared_n = lv_shared_n + 1.
        CONCATENATE lv_reqs_acc ', ' ls_obj-parent_req INTO lv_reqs_acc.
      ELSE.
        IF lv_shared_n > 1.
          append_md( |- `{ lv_prev_key }` -> Requests: { lv_reqs_acc }| ).
          lv_has_sh = abap_true.
        ENDIF.
        lv_prev_key = lv_cur_key.
        lv_reqs_acc = ls_obj-parent_req.
        lv_shared_n = 1.
      ENDIF.
    ENDLOOP.
    IF lv_shared_n > 1.
      append_md( |- `{ lv_prev_key }` -> Requests: { lv_reqs_acc }| ).
      lv_has_sh = abap_true.
    ENDIF.
    IF lv_has_sh = abap_false.
      append_md( '- Nenhum objeto compartilhado entre requests do lote.' ).
    ENDIF.
    append_md( '' ).

    append_md( '### Ocorrencias em Outras Requests Fora do Lote' ).
    append_md( '' ).
    IF mv_level <> 'COMPLETA' OR p_ext = abap_false.
      append_md( '- Consulta externa desabilitada.' ).
    ELSEIF mt_ext_occ IS INITIAL.
      append_md( '- Nenhuma ocorrencia externa encontrada.' ).
    ELSE.
      append_md( '| Objeto | Request Externa | Pai | Status | Usuario | Data | Descricao |' ).
      append_md( '|---|---|---|---|---|---|---|' ).
      LOOP AT mt_ext_occ INTO ls_ext.
        append_md( |\| { ls_ext-pgmid } { ls_ext-object } { ls_ext-obj_name } \| { ls_ext-trkorr } \| { ls_ext-parent_req } \| { get_status_text( ls_ext-trstatus ) } \| { ls_ext-as4user } \| { ls_ext-as4date } \| { escape_md( ls_ext-as4text ) } \|| ).
      ENDLOOP.
    ENDIF.
    append_md( '' ).

    append_md( '### Referencias de Dependencia Identificadas na Janela' ).
    append_md( '' ).
    IF mt_deps IS INITIAL.
      append_md( '- Nenhuma referencia cruzada direta detectada automaticamente nos diffs.' ).
    ELSE.
      append_md( '| Request Origem | Objeto Origem | Objeto Referenciado | Tipo de Evidencia | Request(s) no Lote |' ).
      append_md( '|---|---|---|---|---|' ).
      LOOP AT mt_deps INTO ls_dep.
        append_md( |\| { ls_dep-source_req } \| { ls_dep-source_obj } \| { ls_dep-target_obj } \| { ls_dep-ref_type } \| { ls_dep-target_reqs } \|| ).
      ENDLOOP.
    ENDIF.
    append_md( '' ).
  ENDMETHOD.

  METHOD download_markdown.
    DATA: lv_filename TYPE string,
          lv_path     TYPE string,
          lv_fullpath TYPE string,
          lv_action   TYPE i.

    IF p_file IS NOT INITIAL.
      lv_fullpath = p_file.
    ELSE.
      lv_filename = |sap-transport-review-{ sy-sysid }-{ sy-datum }-{ sy-uzeit }.md|.
      cl_gui_frontend_services=>file_save_dialog(
        EXPORTING
          window_title      = 'Salvar exportacao Markdown para revisao'
          default_extension = 'md'
          default_file_name = lv_filename
          file_filter       = 'Markdown (*.md)|*.md|Todos os arquivos (*.*)|*.*'
        CHANGING
          filename          = lv_filename
          path              = lv_path
          fullpath          = lv_fullpath
          user_action       = lv_action
        EXCEPTIONS
          OTHERS            = 1 ).

      IF sy-subrc <> 0 OR lv_action <> cl_gui_frontend_services=>action_ok.
        MESSAGE 'Download cancelado pelo usuario.' TYPE 'I'.
        RETURN.
      ENDIF.
    ENDIF.

    cl_gui_frontend_services=>gui_download(
      EXPORTING
        filename                = lv_fullpath
        filetype                = 'ASC'
        codepage                = '4110'
        write_field_separator   = space
      CHANGING
        data_tab                = mt_md
      EXCEPTIONS
        file_write_error        = 1
        no_batch                = 2
        gui_refuse_filetransfer = 3
        invalid_type            = 4
        no_authority            = 5
        unknown_error           = 6
        OTHERS                  = 7 ).

    IF sy-subrc <> 0.
      MESSAGE 'Erro ao salvar arquivo local via GUI_DOWNLOAD.' TYPE 'E'.
    ELSE.
      rv_saved = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD is_diff_supported.
    rv_support = abap_false.
    IF ( iv_pgmid = 'R3TR' AND ( iv_object = 'PROG' OR iv_object = 'CLAS' ) ) OR
       ( iv_pgmid = 'LIMU' AND ( iv_object = 'REPS' OR iv_object = 'METH' OR
                                 iv_object = 'CPUB' OR iv_object = 'CPRI' OR
                                 iv_object = 'CPRO' OR iv_object = 'CLSD' ) ).
      rv_support = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD get_status_text.
    CASE iv_status.
      WHEN 'D'. rv_text = 'D (Modificavel)'.
      WHEN 'L'. rv_text = 'L (Modificavel, protegida)'.
      WHEN 'O'. rv_text = 'O (Liberada, importacao iniciada)'.
      WHEN 'R'. rv_text = 'R (Liberada)'.
      WHEN 'N'. rv_text = 'N (Liberada, nao importavel)'.
      WHEN OTHERS. rv_text = iv_status.
    ENDCASE.
  ENDMETHOD.

  METHOD get_func_text.
    CASE iv_func.
      WHEN 'K'. rv_text = 'K (Workbench)'.
      WHEN 'W'. rv_text = 'W (Customizing)'.
      WHEN 'T'. rv_text = 'T (Transport of Copies)'.
      WHEN 'C'. rv_text = 'C (Relocation)'.
      WHEN 'S'. rv_text = 'S (Task Development/Correction)'.
      WHEN 'Q'. rv_text = 'Q (Task Customizing)'.
      WHEN 'X'. rv_text = 'X (Unclassified Task)'.
      WHEN OTHERS. rv_text = iv_func.
    ENDCASE.
  ENDMETHOD.

  METHOD append_md.
    APPEND iv_line TO mt_md.
  ENDMETHOD.

  METHOD escape_md.
    rv_out = iv_text.
    REPLACE ALL OCCURRENCES OF '|' IN rv_out WITH '/'.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf IN rv_out WITH ' '.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>newline IN rv_out WITH ' '.
  ENDMETHOD.

ENDCLASS.

*----------------------------------------------------------------------*
* EVENTS
*----------------------------------------------------------------------*
INITIALIZATION.
  " Textos default caso os Text Elements ainda nao tenham sido criados
  " TEXT-001: Selecao de Transportes e Exportacao

START-OF-SELECTION.
  DATA(lo_extractor) = NEW lcl_transport_extractor( ).
  lo_extractor->run( ).
