*&---------------------------------------------------------------------*
*& Report Z_TRANSPORT_AI_REVIEWER
*&---------------------------------------------------------------------*
*& SAP Transport AI Reviewer - Extrator local de requests/tasks em
*& formato Markdown (schema 2.0) para revisao consultiva assistida por IA.
*&
*& Compatibilidade: SAP ECC (alvo ABAP 7.50+, validar no sistema) e SAP S/4HANA.
*& Execucao: Primeiro plano via SAP GUI (usa GUI_DOWNLOAD).
*&---------------------------------------------------------------------*
REPORT z_transport_ai_reviewer.

CONSTANTS:
  gc_schema_version TYPE string VALUE '2.0',
  gc_ctx_lines      TYPE i      VALUE 3,
  gc_max_vrs_hist   TYPE i      VALUE 5,
  gc_max_ddic_flds  TYPE i      VALUE 80,
  gc_max_e071k_fp   TYPE i      VALUE 20.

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
    as4time    TYPE e070-as4time,
    as4text    TYPE e07t-as4text,
  END OF ty_task_info,

  BEGIN OF ty_obj_item,
    parent_req   TYPE e070-trkorr,
    trkorr       TYPE e071-trkorr,
    tasks        TYPE string,
    pgmid        TYPE e071-pgmid,
    object       TYPE e071-object,
    obj_name     TYPE e071-obj_name,
    objfunc      TYPE e071-objfunc,
    lockflag     TYPE e071-lockflag,
    devclass     TYPE tadir-devclass,
    srcsystem    TYPE tadir-srcsystem,
    diff_supp    TYPE abap_bool,
    ddic_supp    TYPE abap_bool,
    has_del_flag TYPE abap_bool,
  END OF ty_obj_item,

  BEGIN OF ty_corr_item,
    parent_req TYPE e070-trkorr,
    trkorr     TYPE e071-trkorr,
    pgmid      TYPE e071-pgmid,
    object     TYPE e071-object,
    obj_name   TYPE e071-obj_name,
    objfunc    TYPE e071-objfunc,
  END OF ty_corr_item,

  BEGIN OF ty_ext_occ,
    pgmid           TYPE e071-pgmid,
    object          TYPE e071-object,
    obj_name        TYPE e071-obj_name,
    trkorr          TYPE e070-trkorr,
    trfunction      TYPE e070-trfunction,
    parent_req      TYPE e070-strkorr,
    parent_func     TYPE e070-trfunction,
    parent_status   TYPE e070-trstatus,
    parent_user     TYPE e070-as4user,
    parent_date     TYPE e070-as4date,
    parent_text     TYPE e07t-as4text,
    trstatus        TYPE e070-trstatus,
    as4user         TYPE e070-as4user,
    as4date         TYPE e070-as4date,
    as4text         TYPE e07t-as4text,
  END OF ty_ext_occ,

  BEGIN OF ty_ext_toc_group,
    pgmid       TYPE e071-pgmid,
    object      TYPE e071-object,
    obj_name    TYPE e071-obj_name,
    toc_count   TYPE i,
    latest_req  TYPE e070-trkorr,
    latest_date TYPE e070-as4date,
    latest_user TYPE e070-as4user,
  END OF ty_ext_toc_group,

  BEGIN OF ty_e071k_summary,
    parent_req    TYPE e070-trkorr,
    pgmid         TYPE e071-pgmid,
    object        TYPE e071-object,
    obj_name      TYPE e071-obj_name,
    total_rows    TYPE i,
    generic_cnt   TYPE i,
    wild_full_cnt TYPE i,
    wild_pref_cnt TYPE i,
    wild_mid_cnt  TYPE i,
    missing_cnt   TYPE i,
    uninterp_cnt  TYPE i,
    fp_total      TYPE i,
    fp_truncated  TYPE abap_bool,
    fingerprints  TYPE string,
    key_status    TYPE string,
  END OF ty_e071k_summary,

  BEGIN OF ty_param_ref,
    source_req TYPE e070-trkorr,
    source_obj TYPE string,
    param_kind TYPE string,
    param_name TYPE string,
    evidence   TYPE string,
  END OF ty_param_ref,

  BEGIN OF ty_dep_ref,
    source_req  TYPE e070-trkorr,
    source_obj  TYPE string,
    target_obj  TYPE string,
    ref_type    TYPE string,
    target_reqs TYPE string,
  END OF ty_dep_ref,

  BEGIN OF ty_vrs_hist,
    versno  TYPE vrsd-versno,
    korrnum TYPE vrsd-korrnum,
    author  TYPE vrsd-author,
    datum   TYPE vrsd-datum,
    zeit    TYPE vrsd-zeit,
  END OF ty_vrs_hist,

  ty_vrs_hist_tab TYPE STANDARD TABLE OF ty_vrs_hist WITH DEFAULT KEY,
  ty_str_tab      TYPE STANDARD TABLE OF string WITH DEFAULT KEY,

  BEGIN OF ty_diff_res,
    unit_name       TYPE string,
    semantic_name   TYPE string,
    unit_type       TYPE string,
    vrs_key_used    TYPE string,
    before_ver      TYPE string,
    after_ver       TYPE string,
    status_label    TYPE string,
    before_prov     TYPE string,
    after_prov      TYPE string,
    base_quality    TYPE string,
    limit_note      TYPE string,
    lines_added     TYPE i,
    lines_removed   TYPE i,
    truncated       TYPE abap_bool,
    is_context_only TYPE abap_bool,
    code_format     TYPE string,
    diff_lines      TYPE ty_str_tab,
    context_lines   TYPE ty_str_tab,
    added_code      TYPE ty_str_tab,
    vrs_history     TYPE ty_vrs_hist_tab,
    ddic_lines      TYPE ty_str_tab,
  END OF ty_diff_res,

  BEGIN OF ty_pseudo_map,
    raw_value    TYPE string,
    pseudo_value TYPE string,
  END OF ty_pseudo_map,

  BEGIN OF ty_sec_alert,
    line_no    TYPE i,
    alert_type TYPE string,
  END OF ty_sec_alert,

  BEGIN OF ty_coverage,
    requests          TYPE i,
    tasks             TYPE i,
    repo_objects      TYPE i,
    corr_entries      TYPE i,
    raw_e071_rows     TYPE i,
    dedup_removed     TYPE i,
    diff_supported    TYPE i,
    ddic_enriched     TYPE i,
    inventory_only    TYPE i,
    compared          TYPE i,
    no_diff           TYPE i,
    new_proven        TYPE i,
    no_base_context   TYPE i,
    deleted           TYPE i,
    inactive_missing  TYPE i,
    read_or_auth_err  TYPE i,
    inconclusive      TYPE i,
    truncated         TYPE i,
    comps_deduped     TYPE i,
    e071k_objects     TYPE i,
    param_refs        TYPE i,
    ext_total         TYPE i,
    ext_filtered_date TYPE i,
    ext_modifiable    TYPE i,
    ext_toc_grouped   TYPE i,
    ext_shown         TYPE i,
    ext_truncated_obj TYPE i,
  END OF ty_coverage.

DATA:
  gv_trkorr TYPE e070-trkorr.

SELECTION-SCREEN BEGIN OF BLOCK b_sel WITH FRAME TITLE TEXT-001.
  SELECT-OPTIONS: s_trkorr FOR gv_trkorr OBLIGATORY.
  PARAMETERS:
    p_tarsy  TYPE e070-tarsystem,
    p_level  TYPE char15 DEFAULT 'COMPLETA' OBLIGATORY,
    p_seq    TYPE char255,
    p_maxln  TYPE i DEFAULT 400 OBLIGATORY,
    p_ext    TYPE abap_bool AS CHECKBOX DEFAULT abap_true,
    p_extday TYPE i DEFAULT 90,
    p_extmax TYPE i DEFAULT 10,
    p_extall TYPE abap_bool AS CHECKBOX DEFAULT abap_false,
    p_ddic   TYPE abap_bool AS CHECKBOX DEFAULT abap_true,
    p_pseudo TYPE abap_bool AS CHECKBOX DEFAULT abap_false,
    p_secchk TYPE abap_bool AS CHECKBOX DEFAULT abap_true,
    p_file   TYPE string LOWER CASE.
SELECTION-SCREEN END OF BLOCK b_sel.

*----------------------------------------------------------------------*
* CLASS lcl_diff_engine DEFINITION
*----------------------------------------------------------------------*
CLASS lcl_diff_engine DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS compute_diff
      IMPORTING
        it_before        TYPE STANDARD TABLE
        it_after         TYPE STANDARD TABLE
        iv_max_lines     TYPE i
        iv_context_lines TYPE i DEFAULT 3
      EXPORTING
        et_diff_lines    TYPE ty_str_tab
        et_added_code    TYPE ty_str_tab
        ev_added         TYPE i
        ev_removed       TYPE i
        ev_truncated     TYPE abap_bool.
ENDCLASS.

*----------------------------------------------------------------------*
* CLASS lcl_diff_engine IMPLEMENTATION
*----------------------------------------------------------------------*
CLASS lcl_diff_engine IMPLEMENTATION.
  METHOD compute_diff.
    TYPES:
      BEGIN OF ty_op,
        kind     TYPE c LENGTH 1, " =, -, +
        old_line TYPE i,
        new_line TYPE i,
        text     TYPE string,
      END OF ty_op.

    DATA: lt_old       TYPE ty_str_tab,
          lt_new       TYPE ty_str_tab,
          lt_ops       TYPE STANDARD TABLE OF ty_op,
          ls_op        TYPE ty_op,
          lt_emit      TYPE STANDARD TABLE OF abap_bool,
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
          lv_ops_cnt   TYPE i,
          lv_lo        TYPE i,
          lv_hi        TYPE i,
          lv_hunk_open TYPE abap_bool,
          lv_lookahead TYPE i VALUE 40,
          lv_ctx       TYPE i,
          lv_emit_flag TYPE abap_bool.

    CLEAR: et_diff_lines, et_added_code, ev_added, ev_removed, ev_truncated.

    lv_ctx = iv_context_lines.
    IF lv_ctx < 0.
      lv_ctx = 0.
    ENDIF.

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
          CLEAR ls_op.
          ls_op-kind     = '='.
          ls_op-old_line = lv_i.
          ls_op-new_line = lv_j.
          ls_op-text     = lv_old_line.
          APPEND ls_op TO lt_ops.
          lv_i = lv_i + 1.
          lv_j = lv_j + 1.
          CONTINUE.
        ENDIF.

        lv_found_old = 0.
        lv_found_new = 0.

        lv_k = 1.
        WHILE lv_k <= lv_lookahead AND ( lv_j + lv_k ) <= lv_new_cnt.
          lv_index = lv_j + lv_k.
          READ TABLE lt_new INDEX lv_index INTO lv_line.
          IF lv_line = lv_old_line.
            lv_found_new = lv_index.
            EXIT.
          ENDIF.
          lv_k = lv_k + 1.
        ENDWHILE.

        lv_k = 1.
        WHILE lv_k <= lv_lookahead AND ( lv_i + lv_k ) <= lv_old_cnt.
          lv_index = lv_i + lv_k.
          READ TABLE lt_old INDEX lv_index INTO lv_line.
          IF lv_line = lv_new_line.
            lv_found_old = lv_index.
            EXIT.
          ENDIF.
          lv_k = lv_k + 1.
        ENDWHILE.

        IF lv_found_new > 0 AND ( lv_found_old = 0 OR ( lv_found_new - lv_j ) <= ( lv_found_old - lv_i ) ).
          WHILE lv_j < lv_found_new.
            READ TABLE lt_new INDEX lv_j INTO lv_new_line.
            ev_added = ev_added + 1.
            APPEND lv_new_line TO et_added_code.
            CLEAR ls_op.
            ls_op-kind     = '+'.
            ls_op-old_line = lv_i.
            ls_op-new_line = lv_j.
            ls_op-text     = lv_new_line.
            APPEND ls_op TO lt_ops.
            lv_j = lv_j + 1.
          ENDWHILE.
        ELSEIF lv_found_old > 0.
          WHILE lv_i < lv_found_old.
            READ TABLE lt_old INDEX lv_i INTO lv_old_line.
            ev_removed = ev_removed + 1.
            CLEAR ls_op.
            ls_op-kind     = '-'.
            ls_op-old_line = lv_i.
            ls_op-new_line = lv_j.
            ls_op-text     = lv_old_line.
            APPEND ls_op TO lt_ops.
            lv_i = lv_i + 1.
          ENDWHILE.
        ELSE.
          ev_removed = ev_removed + 1.
          ev_added   = ev_added + 1.
          APPEND lv_new_line TO et_added_code.
          CLEAR ls_op.
          ls_op-kind     = '-'.
          ls_op-old_line = lv_i.
          ls_op-new_line = lv_j.
          ls_op-text     = lv_old_line.
          APPEND ls_op TO lt_ops.
          CLEAR ls_op.
          ls_op-kind     = '+'.
          ls_op-old_line = lv_i.
          ls_op-new_line = lv_j.
          ls_op-text     = lv_new_line.
          APPEND ls_op TO lt_ops.
          lv_i = lv_i + 1.
          lv_j = lv_j + 1.
        ENDIF.

      ELSEIF lv_i <= lv_old_cnt.
        READ TABLE lt_old INDEX lv_i INTO lv_old_line.
        ev_removed = ev_removed + 1.
        CLEAR ls_op.
        ls_op-kind     = '-'.
        ls_op-old_line = lv_i.
        ls_op-new_line = lv_j.
        ls_op-text     = lv_old_line.
        APPEND ls_op TO lt_ops.
        lv_i = lv_i + 1.

      ELSE.
        READ TABLE lt_new INDEX lv_j INTO lv_new_line.
        ev_added = ev_added + 1.
        APPEND lv_new_line TO et_added_code.
        CLEAR ls_op.
        ls_op-kind     = '+'.
        ls_op-old_line = lv_i.
        ls_op-new_line = lv_j.
        ls_op-text     = lv_new_line.
        APPEND ls_op TO lt_ops.
        lv_j = lv_j + 1.
      ENDIF.
    ENDWHILE.

    IF ev_added = 0 AND ev_removed = 0.
      RETURN.
    ENDIF.

    " Marca linhas a emitir com contexto em torno de cada mudanca
    lv_ops_cnt = lines( lt_ops ).
    DO lv_ops_cnt TIMES.
      APPEND abap_false TO lt_emit.
    ENDDO.

    LOOP AT lt_ops INTO ls_op WHERE kind = '+' OR kind = '-'.
      lv_index = sy-tabix.
      lv_lo = lv_index - lv_ctx.
      IF lv_lo < 1.
        lv_lo = 1.
      ENDIF.
      lv_hi = lv_index + lv_ctx.
      IF lv_hi > lv_ops_cnt.
        lv_hi = lv_ops_cnt.
      ENDIF.
      lv_k = lv_lo.
      WHILE lv_k <= lv_hi.
        MODIFY lt_emit FROM abap_true INDEX lv_k.
        lv_k = lv_k + 1.
      ENDWHILE.
    ENDLOOP.

    " Emite hunks com cabecalho @@ -old,+new @@
    lv_hunk_open = abap_false.
    LOOP AT lt_ops INTO ls_op.
      lv_index = sy-tabix.
      READ TABLE lt_emit INDEX lv_index INTO lv_emit_flag.
      IF lv_emit_flag = abap_false.
        lv_hunk_open = abap_false.
        CONTINUE.
      ENDIF.

      IF lv_hunk_open = abap_false.
        lv_hunk_open = abap_true.
        lv_line = |@@ -{ ls_op-old_line },+{ ls_op-new_line } @@|.
        IF lv_out_cnt < iv_max_lines.
          APPEND lv_line TO et_diff_lines.
          lv_out_cnt = lv_out_cnt + 1.
        ELSE.
          ev_truncated = abap_true.
          EXIT.
        ENDIF.
      ENDIF.

      CASE ls_op-kind.
        WHEN '='.
          CONCATENATE ' ' ls_op-text INTO lv_line RESPECTING BLANKS.
        WHEN '-'.
          CONCATENATE '-' ls_op-text INTO lv_line RESPECTING BLANKS.
        WHEN '+'.
          CONCATENATE '+' ls_op-text INTO lv_line RESPECTING BLANKS.
      ENDCASE.

      IF lv_out_cnt < iv_max_lines.
        APPEND lv_line TO et_diff_lines.
        lv_out_cnt = lv_out_cnt + 1.
      ELSE.
        ev_truncated = abap_true.
        EXIT.
      ENDIF.
    ENDLOOP.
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
      mt_requests     TYPE STANDARD TABLE OF ty_req_info,
      mt_tasks        TYPE STANDARD TABLE OF ty_task_info,
      mt_objects      TYPE STANDARD TABLE OF ty_obj_item,
      mt_corr_entries TYPE STANDARD TABLE OF ty_corr_item,
      mt_e071k_sum    TYPE STANDARD TABLE OF ty_e071k_summary,
      mt_ext_occ      TYPE STANDARD TABLE OF ty_ext_occ,
      mt_ext_toc_grp  TYPE STANDARD TABLE OF ty_ext_toc_group,
      mt_deps         TYPE STANDARD TABLE OF ty_dep_ref,
      mt_param_refs   TYPE STANDARD TABLE OF ty_param_ref,
      mt_warnings     TYPE ty_str_tab,
      mt_md           TYPE ty_str_tab,
      mt_pseudo_users TYPE STANDARD TABLE OF ty_pseudo_map,
      mt_sec_alerts   TYPE STANDARD TABLE OF ty_sec_alert,
      mt_seen_comps   TYPE ty_str_tab,
      ms_cov          TYPE ty_coverage,
      mv_level        TYPE string.

    METHODS resolve_requests_and_tasks.
    METHODS load_objects.
    METHODS load_e071k_summaries.
    METHODS load_external_occurrences.
    METHODS extract_object_diffs
      IMPORTING
        is_obj   TYPE ty_obj_item
      EXPORTING
        et_diffs TYPE STANDARD TABLE.
    METHODS extract_ddic_metadata
      IMPORTING
        is_obj        TYPE ty_obj_item
      RETURNING
        VALUE(rs_res) TYPE ty_diff_res.
    METHODS resolve_func_module
      IMPORTING
        iv_funcname TYPE e071-obj_name
      EXPORTING
        ev_pname    TYPE tfdir-pname
        ev_inc_name TYPE sy-repid
        ev_found    TYPE abap_bool.
    METHODS resolve_method_from_objname
      IMPORTING
        iv_obj_name     TYPE e071-obj_name
      EXPORTING
        ev_clsname      TYPE seoclsname
        ev_mtdname      TYPE seocpdname
        ev_inc_name     TYPE sy-repid
        ev_vrs_key      TYPE vrsd-objname
        ev_semantic     TYPE string
        ev_resolved     TYPE abap_bool
        ev_note         TYPE string.
    METHODS resolve_method_from_include
      IMPORTING
        iv_clsname      TYPE seoclsname
        iv_inc_name     TYPE sy-repid
      EXPORTING
        ev_mtdname      TYPE seocpdname
        ev_vrs_key      TYPE vrsd-objname
        ev_semantic     TYPE string
        ev_resolved     TYPE abap_bool
        ev_note         TYPE string.
    METHODS format_method_index_3
      IMPORTING
        iv_indx         TYPE any
      RETURNING
        VALUE(rv_idx3)  TYPE string.
    METHODS decode_method_index_3
      IMPORTING
        iv_idx3         TYPE string
      RETURNING
        VALUE(rv_num)   TYPE i.
    METHODS read_vrsd_and_diff
      IMPORTING
        iv_vrs_type     TYPE vrsd-objtype
        iv_vrs_name     TYPE vrsd-objname
        iv_alt_vrs_name TYPE vrsd-objname OPTIONAL
        iv_prog_name    TYPE sy-repid
        iv_semantic     TYPE string OPTIONAL
        iv_req          TYPE e070-trkorr
        iv_tasks_str    TYPE string
        iv_is_deleted   TYPE abap_bool DEFAULT abap_false
        iv_inc_resolved TYPE abap_bool DEFAULT abap_true
        iv_res_note     TYPE string OPTIONAL
      RETURNING
        VALUE(rs_res)   TYPE ty_diff_res.
    METHODS copy_context_lines
      IMPORTING
        it_source       TYPE STANDARD TABLE
      EXPORTING
        et_context      TYPE ty_str_tab
        ev_truncated    TYPE abap_bool.
    METHODS collect_dependencies
      IMPORTING
        is_obj        TYPE ty_obj_item
        iv_unit_label TYPE string
        it_added_code TYPE ty_str_tab.
    METHODS collect_param_refs
      IMPORTING
        is_obj        TYPE ty_obj_item
        iv_unit_label TYPE string
        it_code_lines TYPE ty_str_tab
        iv_is_context TYPE abap_bool DEFAULT abap_false.
    METHODS get_base_quality_text
      IMPORTING
        iv_korrnum     TYPE vrsd-korrnum
        iv_fallback    TYPE abap_bool DEFAULT abap_false
        iv_no_base     TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rv_text) TYPE string.
    METHODS register_coverage_status
      IMPORTING
        is_diff TYPE ty_diff_res.
    METHODS scan_secrets_in_markdown.
    METHODS build_markdown.
    METHODS download_markdown RETURNING VALUE(rv_saved) TYPE abap_bool.
    METHODS is_corr_entry
      IMPORTING
        iv_pgmid          TYPE e071-pgmid
        iv_object         TYPE e071-object
      RETURNING
        VALUE(rv_is_corr) TYPE abap_bool.
    METHODS is_diff_supported
      IMPORTING
        iv_pgmid          TYPE e071-pgmid
        iv_object         TYPE e071-object
      RETURNING
        VALUE(rv_support) TYPE abap_bool.
    METHODS is_ddic_supported
      IMPORTING
        iv_pgmid          TYPE e071-pgmid
        iv_object         TYPE e071-object
      RETURNING
        VALUE(rv_support) TYPE abap_bool.
    METHODS pseudo_user
      IMPORTING
        iv_user       TYPE any
      RETURNING
        VALUE(rv_out) TYPE string.
    METHODS get_target_info
      EXPORTING
        ev_target TYPE string
        ev_origin TYPE string.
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
    METHODS append_task_unique
      IMPORTING
        iv_task TYPE e071-trkorr
      CHANGING
        cv_list TYPE string.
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

    IF p_extall = abap_false AND p_ext = abap_true.
      IF p_extday < 0.
        MESSAGE 'Janela de dias do historico externo deve ser >= 0.' TYPE 'E'.
      ENDIF.
      IF p_extmax <= 0.
        MESSAGE 'Limite de detalhes externos por objeto deve ser > 0.' TYPE 'E'.
      ENDIF.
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
    load_e071k_summaries( ).

    IF mv_level = 'COMPLETA' AND p_ext = abap_true.
      load_external_occurrences( ).
    ENDIF.

    build_markdown( ).

    IF p_secchk = abap_true.
      scan_secrets_in_markdown( ).
    ENDIF.

    CHECK download_markdown( ) = abap_true.

    lv_msg = |Exportacao concluida: { lines( mt_requests ) } request(s), { lines( mt_objects ) } objeto(s) repositorio, { lines( mt_corr_entries ) } registro(s) CORR.|.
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
      SORT lt_all_korr.
      DELETE ADJACENT DUPLICATES FROM lt_all_korr.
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
      ls_task-as4time    = ls_e070-as4time.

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
    ms_cov-requests = lines( mt_requests ).
    ms_cov-tasks    = lines( mt_tasks ).
  ENDMETHOD.

  METHOD load_objects.
    DATA: lt_korr     TYPE STANDARD TABLE OF e070-trkorr,
          ls_req      TYPE ty_req_info,
          ls_task     TYPE ty_task_info,
          lt_e071     TYPE STANDARD TABLE OF e071,
          ls_e071     TYPE e071,
          ls_obj      TYPE ty_obj_item,
          ls_corr     TYPE ty_corr_item,
          ls_tadir    TYPE tadir,
          lv_parent   TYPE e070-trkorr,
          lv_idx      TYPE sy-tabix.

    LOOP AT mt_requests INTO ls_req.
      APPEND ls_req-trkorr TO lt_korr.
    ENDLOOP.
    LOOP AT mt_tasks INTO ls_task.
      APPEND ls_task-trkorr TO lt_korr.
    ENDLOOP.

    IF lt_korr IS INITIAL.
      RETURN.
    ENDIF.

    SORT lt_korr.
    DELETE ADJACENT DUPLICATES FROM lt_korr.

    SELECT * FROM e071
      INTO TABLE lt_e071
      FOR ALL ENTRIES IN lt_korr
      WHERE trkorr = lt_korr-table_line.

    ms_cov-raw_e071_rows = lines( lt_e071 ).
    SORT lt_e071 BY trkorr pgmid object obj_name.

    LOOP AT lt_e071 INTO ls_e071.
      READ TABLE mt_requests INTO ls_req WITH KEY trkorr = ls_e071-trkorr.
      IF sy-subrc = 0.
        lv_parent = ls_req-trkorr.
      ELSE.
        READ TABLE mt_tasks INTO ls_task WITH KEY trkorr = ls_e071-trkorr.
        IF sy-subrc = 0.
          lv_parent = ls_task-parent_req.
        ELSE.
          lv_parent = ls_e071-trkorr.
        ENDIF.
      ENDIF.

      " Separa registros de controle/liberacao (CORR RELE, MERG, ATTR, COMM...)
      IF is_corr_entry( iv_pgmid = ls_e071-pgmid iv_object = ls_e071-object ) = abap_true.
        READ TABLE mt_corr_entries WITH KEY parent_req = lv_parent
                                            trkorr     = ls_e071-trkorr
                                            pgmid      = ls_e071-pgmid
                                            object     = ls_e071-object
                                            obj_name   = ls_e071-obj_name
                                   TRANSPORTING NO FIELDS.
        IF sy-subrc <> 0.
          CLEAR ls_corr.
          ls_corr-parent_req = lv_parent.
          ls_corr-trkorr     = ls_e071-trkorr.
          ls_corr-pgmid      = ls_e071-pgmid.
          ls_corr-object     = ls_e071-object.
          ls_corr-obj_name   = ls_e071-obj_name.
          IF p_pseudo = abap_true.
            " CORR pode incluir usuario no nome composto.
            ls_corr-obj_name = '[omitido]'.
          ENDIF.
          ls_corr-objfunc    = ls_e071-objfunc.
          APPEND ls_corr TO mt_corr_entries.
        ENDIF.
        CONTINUE.
      ENDIF.

      " Deduplica inventario por (request pai, pgmid, object, obj_name) preservando tasks
      READ TABLE mt_objects INTO ls_obj
        WITH KEY parent_req = lv_parent
                 pgmid      = ls_e071-pgmid
                 object     = ls_e071-object
                 obj_name   = ls_e071-obj_name.
      IF sy-subrc = 0.
        lv_idx = sy-tabix.
        append_task_unique( EXPORTING iv_task = ls_e071-trkorr CHANGING cv_list = ls_obj-tasks ).
        IF ls_e071-objfunc = 'D'.
          ls_obj-has_del_flag = abap_true.
          ls_obj-objfunc      = 'D'.
        ENDIF.
        MODIFY mt_objects FROM ls_obj INDEX lv_idx.
        ms_cov-dedup_removed = ms_cov-dedup_removed + 1.
        CONTINUE.
      ENDIF.

      CLEAR ls_obj.
      ls_obj-parent_req = lv_parent.
      ls_obj-trkorr     = ls_e071-trkorr.
      ls_obj-tasks      = ls_e071-trkorr.
      ls_obj-pgmid      = ls_e071-pgmid.
      ls_obj-object     = ls_e071-object.
      ls_obj-obj_name   = ls_e071-obj_name.
      ls_obj-objfunc    = ls_e071-objfunc.
      ls_obj-lockflag   = ls_e071-lockflag.
      IF ls_e071-objfunc = 'D'.
        ls_obj-has_del_flag = abap_true.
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
      ls_obj-ddic_supp = is_ddic_supported( iv_pgmid = ls_obj-pgmid iv_object = ls_obj-object ).
      APPEND ls_obj TO mt_objects.
    ENDLOOP.

    SORT mt_objects BY parent_req pgmid object obj_name.
    SORT mt_corr_entries BY parent_req trkorr pgmid object obj_name.
    ms_cov-repo_objects = lines( mt_objects ).
    ms_cov-corr_entries = lines( mt_corr_entries ).
  ENDMETHOD.

  METHOD load_e071k_summaries.
    DATA: lt_tabu_objs TYPE STANDARD TABLE OF ty_obj_item,
          ls_obj       TYPE ty_obj_item,
          lt_korr      TYPE STANDARD TABLE OF e070-trkorr,
          ls_req       TYPE ty_req_info,
          ls_task      TYPE ty_task_info,
          lt_e071k     TYPE STANDARD TABLE OF e071k,
          ls_e071k     TYPE e071k,
          ls_sum       TYPE ty_e071k_summary,
          lv_parent    TYPE e070-trkorr,
          lv_tabkey    TYPE string,
          lv_norm      TYPE string,
          lv_hash      TYPE string,
          lv_fp12      TYPE string,
          lt_fps       TYPE ty_str_tab,
          lv_fp_cnt    TYPE i,
          lv_fp_line   TYPE string.

    CLEAR mt_e071k_sum.

    LOOP AT mt_objects INTO ls_obj WHERE object = 'TABU' OR object = 'VDAT'.
      APPEND ls_obj TO lt_tabu_objs.
    ENDLOOP.
    IF lt_tabu_objs IS INITIAL.
      RETURN.
    ENDIF.

    LOOP AT mt_requests INTO ls_req.
      APPEND ls_req-trkorr TO lt_korr.
    ENDLOOP.
    LOOP AT mt_tasks INTO ls_task.
      APPEND ls_task-trkorr TO lt_korr.
    ENDLOOP.
    SORT lt_korr.
    DELETE ADJACENT DUPLICATES FROM lt_korr.

    IF lt_korr IS NOT INITIAL.
      SELECT * FROM e071k
        INTO TABLE lt_e071k
        FOR ALL ENTRIES IN lt_korr
        WHERE trkorr = lt_korr-table_line
          AND ( object = 'TABU' OR object = 'VDAT' ).
    ENDIF.

    LOOP AT lt_tabu_objs INTO ls_obj.
      CLEAR: ls_sum, lt_fps, lv_fp_cnt, lv_fp_line.
      ls_sum-parent_req = ls_obj-parent_req.
      ls_sum-pgmid      = ls_obj-pgmid.
      ls_sum-object     = ls_obj-object.
      ls_sum-obj_name   = ls_obj-obj_name.

      LOOP AT lt_e071k INTO ls_e071k
        WHERE pgmid   = ls_obj-pgmid
          AND object  = ls_obj-object
          AND objname = ls_obj-obj_name.

        READ TABLE mt_requests INTO ls_req WITH KEY trkorr = ls_e071k-trkorr.
        IF sy-subrc = 0.
          lv_parent = ls_req-trkorr.
        ELSE.
          READ TABLE mt_tasks INTO ls_task WITH KEY trkorr = ls_e071k-trkorr.
          IF sy-subrc = 0.
            lv_parent = ls_task-parent_req.
          ELSE.
            CONTINUE.
          ENDIF.
        ENDIF.
        IF lv_parent <> ls_obj-parent_req.
          CONTINUE.
        ENDIF.

        ls_sum-total_rows = ls_sum-total_rows + 1.
        lv_tabkey = ls_e071k-tabkey.
        SHIFT lv_tabkey RIGHT DELETING TRAILING space.

        IF lv_tabkey IS INITIAL.
          ls_sum-missing_cnt = ls_sum-missing_cnt + 1.
          CONTINUE.
        ENDIF.

        IF lv_tabkey CA '*'.
          ls_sum-generic_cnt = ls_sum-generic_cnt + 1.
          DATA(lv_tlen) = strlen( lv_tabkey ).
          FIND FIRST OCCURRENCE OF '*' IN lv_tabkey MATCH OFFSET DATA(lv_star_pos).
          IF lv_tabkey = '*'.
            ls_sum-wild_full_cnt = ls_sum-wild_full_cnt + 1.
          ELSEIF lv_star_pos = lv_tlen - 1.
            ls_sum-wild_pref_cnt = ls_sum-wild_pref_cnt + 1.
          ELSE.
            ls_sum-wild_mid_cnt = ls_sum-wild_mid_cnt + 1.
          ENDIF.
          CONTINUE.
        ENDIF.

        " Verifica caracteres de controle nao imprimiveis ou chaves nao interpretaveis
        FIND FIRST OCCURRENCE OF REGEX '[[:cntrl:]]' IN lv_tabkey.
        IF sy-subrc = 0.
          ls_sum-uninterp_cnt = ls_sum-uninterp_cnt + 1.
          CONTINUE.
        ENDIF.

        lv_norm = |{ ls_e071k-pgmid }\|{ ls_e071k-object }\|{ ls_e071k-objname }\|{ lv_tabkey }|.
        CLEAR lv_hash.
        TRY.
            cl_abap_message_digest=>calculate_hash_for_char(
              EXPORTING
                if_algorithm  = 'SHA256'
                if_data       = lv_norm
              IMPORTING
                ef_hashstring = lv_hash ).
          CATCH cx_abap_message_digest.
            ls_sum-uninterp_cnt = ls_sum-uninterp_cnt + 1.
            CONTINUE.
        ENDTRY.

        IF strlen( lv_hash ) >= 12.
          lv_fp12 = lv_hash(12).
          READ TABLE lt_fps WITH KEY table_line = lv_fp12 TRANSPORTING NO FIELDS.
          IF sy-subrc <> 0.
            APPEND lv_fp12 TO lt_fps.
          ENDIF.
        ELSE.
          ls_sum-uninterp_cnt = ls_sum-uninterp_cnt + 1.
        ENDIF.
      ENDLOOP.

      SORT lt_fps.
      ls_sum-fp_total = lines( lt_fps ).

      LOOP AT lt_fps INTO lv_fp12.
        lv_fp_cnt = lv_fp_cnt + 1.
        IF lv_fp_cnt > gc_max_e071k_fp.
          ls_sum-fp_truncated = abap_true.
          EXIT.
        ENDIF.
        IF lv_fp_line IS INITIAL.
          lv_fp_line = lv_fp12.
        ELSE.
          CONCATENATE lv_fp_line ', ' lv_fp12 INTO lv_fp_line.
        ENDIF.
      ENDLOOP.

      IF ls_sum-fp_truncated = abap_true.
        ls_sum-fingerprints = |{ lv_fp_line } (+{ ls_sum-fp_total - gc_max_e071k_fp } omitido(s))|.
      ELSE.
        ls_sum-fingerprints = lv_fp_line.
      ENDIF.

      IF ls_sum-total_rows = 0.
        ls_sum-missing_cnt = 1.
        ls_sum-key_status  = 'Sem E071K (sobreposicao possivel - cautela)'.
      ELSEIF ls_sum-generic_cnt > 0 OR ls_sum-missing_cnt > 0 OR ls_sum-uninterp_cnt > 0 OR ls_sum-fp_truncated = abap_true.
        ls_sum-key_status  = |Chaves genericas/ausentes/nao interpretaveis (total={ ls_sum-wild_full_cnt }, prefixo={ ls_sum-wild_pref_cnt }, meio={ ls_sum-wild_mid_cnt }; cautela)|.
      ELSE.
        ls_sum-key_status  = 'Chaves exatas (fingerprints SHA-256/12)'.
      ENDIF.

      APPEND ls_sum TO mt_e071k_sum.
    ENDLOOP.

    SORT mt_e071k_sum BY parent_req pgmid object obj_name.
    ms_cov-e071k_objects = lines( mt_e071k_sum ).
  ENDMETHOD.

  METHOD load_external_occurrences.
    DATA: lt_e071_ext   TYPE STANDARD TABLE OF e071,
          ls_e071_ext   TYPE e071,
          lt_ext_korr   TYPE STANDARD TABLE OF e070-trkorr,
          lt_e070_ext   TYPE STANDARD TABLE OF e070,
          lt_e070_par   TYPE STANDARD TABLE OF e070,
          lt_par_korr   TYPE STANDARD TABLE OF e070-trkorr,
          lt_all_korr   TYPE STANDARD TABLE OF e070-trkorr,
          lt_e07t_ext   TYPE STANDARD TABLE OF e07t,
          ls_e070       TYPE e070,
          ls_e070_par   TYPE e070,
          ls_e07t       TYPE e07t,
          ls_ext        TYPE ty_ext_occ,
          lt_ext_raw    TYPE STANDARD TABLE OF ty_ext_occ,
          ls_toc        TYPE ty_ext_toc_group,
          lv_skip       TYPE abap_bool,
          lv_is_mod     TYPE abap_bool,
          lv_is_toc     TYPE abap_bool,
          lv_cutoff     TYPE d,
          lv_prev_obj   TYPE string,
          lv_cur_obj    TYPE string,
          lv_obj_shown  TYPE i,
          lv_idx        TYPE sy-tabix,
          ls_req        TYPE ty_req_info,
          ls_task       TYPE ty_task_info,
          lt_seen_objs  TYPE STANDARD TABLE OF ty_obj_item.

    CLEAR: mt_ext_occ, mt_ext_toc_grp.
    IF mt_objects IS INITIAL.
      RETURN.
    ENDIF.

    IF p_extall = abap_false AND p_extday > 0.
      lv_cutoff = sy-datum - p_extday.
    ENDIF.

    lt_seen_objs = mt_objects.
    SORT lt_seen_objs BY pgmid object obj_name.
    DELETE ADJACENT DUPLICATES FROM lt_seen_objs COMPARING pgmid object obj_name.

    SELECT trkorr pgmid object obj_name FROM e071
      INTO CORRESPONDING FIELDS OF TABLE lt_e071_ext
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

    SELECT trkorr trfunction trstatus strkorr as4user as4date FROM e070
      INTO CORRESPONDING FIELDS OF TABLE lt_e070_ext
      FOR ALL ENTRIES IN lt_ext_korr
      WHERE trkorr = lt_ext_korr-table_line.

    " Identifica requests pai das tasks externas
    LOOP AT lt_e070_ext INTO ls_e070 WHERE strkorr IS NOT INITIAL.
      APPEND ls_e070-strkorr TO lt_par_korr.
    ENDLOOP.

    IF lt_par_korr IS NOT INITIAL.
      SORT lt_par_korr.
      DELETE ADJACENT DUPLICATES FROM lt_par_korr.
      SELECT trkorr trfunction trstatus as4user as4date FROM e070
        INTO CORRESPONDING FIELDS OF TABLE lt_e070_par
        FOR ALL ENTRIES IN lt_par_korr
        WHERE trkorr = lt_par_korr-table_line.
    ENDIF.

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
      ls_ext-trfunction = ls_e070-trfunction.
      ls_ext-parent_req = ls_e070-strkorr.
      ls_ext-trstatus   = ls_e070-trstatus.
      ls_ext-as4user    = ls_e070-as4user.
      ls_ext-as4date    = ls_e070-as4date.

      IF ls_e070-strkorr IS NOT INITIAL.
        READ TABLE lt_e070_par INTO ls_e070_par WITH KEY trkorr = ls_e070-strkorr.
        IF sy-subrc = 0.
          ls_ext-parent_func   = ls_e070_par-trfunction.
          ls_ext-parent_status = ls_e070_par-trstatus.
          ls_ext-parent_user   = ls_e070_par-as4user.
          ls_ext-parent_date   = ls_e070_par-as4date.
        ENDIF.
      ENDIF.

      APPEND ls_ext TO lt_ext_raw.
    ENDLOOP.

    SORT lt_ext_raw BY pgmid object obj_name as4date DESCENDING trkorr.
    DELETE ADJACENT DUPLICATES FROM lt_ext_raw COMPARING pgmid object obj_name trkorr.
    ms_cov-ext_total = lines( lt_ext_raw ).

    " Filtra por janela de dias (preservando modificaveis) e agrupa Transportes de Copia (T)
    LOOP AT lt_ext_raw INTO ls_ext.
      lv_is_mod = abap_false.
      IF ls_ext-trstatus = 'D' OR ls_ext-trstatus = 'L' OR
         ls_ext-parent_status = 'D' OR ls_ext-parent_status = 'L'.
        lv_is_mod = abap_true.
      ENDIF.

      lv_is_toc = abap_false.
      IF ls_ext-trfunction = 'T' OR ls_ext-parent_func = 'T'.
        lv_is_toc = abap_true.
      ENDIF.

      IF lv_is_mod = abap_false AND p_extall = abap_false AND p_extday > 0 AND ls_ext-as4date < lv_cutoff.
        ms_cov-ext_filtered_date = ms_cov-ext_filtered_date + 1.
        CONTINUE.
      ENDIF.

      IF lv_is_toc = abap_true.
        ms_cov-ext_toc_grouped = ms_cov-ext_toc_grouped + 1.
        READ TABLE mt_ext_toc_grp INTO ls_toc
          WITH KEY pgmid = ls_ext-pgmid object = ls_ext-object obj_name = ls_ext-obj_name.
        IF sy-subrc = 0.
          lv_idx = sy-tabix.
          ls_toc-toc_count = ls_toc-toc_count + 1.
          IF ls_ext-as4date >= ls_toc-latest_date.
            ls_toc-latest_date = ls_ext-as4date.
            ls_toc-latest_req  = ls_ext-trkorr.
            ls_toc-latest_user = ls_ext-as4user.
          ENDIF.
          MODIFY mt_ext_toc_grp FROM ls_toc INDEX lv_idx.
        ELSE.
          CLEAR ls_toc.
          ls_toc-pgmid       = ls_ext-pgmid.
          ls_toc-object      = ls_ext-object.
          ls_toc-obj_name    = ls_ext-obj_name.
          ls_toc-toc_count   = 1.
          ls_toc-latest_req  = ls_ext-trkorr.
          ls_toc-latest_date = ls_ext-as4date.
          ls_toc-latest_user = ls_ext-as4user.
          APPEND ls_toc TO mt_ext_toc_grp.
        ENDIF.
        CONTINUE.
      ENDIF.

      IF lv_is_mod = abap_true.
        ms_cov-ext_modifiable = ms_cov-ext_modifiable + 1.
      ENDIF.

      lv_cur_obj = |{ ls_ext-pgmid } { ls_ext-object } { ls_ext-obj_name }|.
      IF lv_cur_obj <> lv_prev_obj.
        lv_prev_obj  = lv_cur_obj.
        lv_obj_shown = 0.
      ENDIF.

      " Limita detalhes por objeto (mantendo modificaveis se p_extall = false)
      IF p_extall = abap_false AND lv_is_mod = abap_false AND lv_obj_shown >= p_extmax.
        ms_cov-ext_truncated_obj = ms_cov-ext_truncated_obj + 1.
        CONTINUE.
      ENDIF.

      lv_obj_shown = lv_obj_shown + 1.
      APPEND ls_ext TO mt_ext_occ.
      APPEND ls_ext-trkorr TO lt_all_korr.
      IF ls_ext-parent_req IS NOT INITIAL.
        APPEND ls_ext-parent_req TO lt_all_korr.
      ENDIF.
    ENDLOOP.

    " Busca descricoes (E07T) somente para as ocorrencias efetivamente exibidas
    IF lt_all_korr IS NOT INITIAL.
      SORT lt_all_korr.
      DELETE ADJACENT DUPLICATES FROM lt_all_korr.
      SELECT * FROM e07t
        INTO TABLE lt_e07t_ext
        FOR ALL ENTRIES IN lt_all_korr
        WHERE trkorr = lt_all_korr-table_line.

      LOOP AT mt_ext_occ INTO ls_ext.
        lv_idx = sy-tabix.
        READ TABLE lt_e07t_ext INTO ls_e07t WITH KEY trkorr = ls_ext-trkorr langu = sy-langu.
        IF sy-subrc <> 0.
          READ TABLE lt_e07t_ext INTO ls_e07t WITH KEY trkorr = ls_ext-trkorr.
        ENDIF.
        IF sy-subrc = 0.
          ls_ext-as4text = ls_e07t-as4text.
        ENDIF.
        IF ls_ext-parent_req IS NOT INITIAL.
          READ TABLE lt_e07t_ext INTO ls_e07t WITH KEY trkorr = ls_ext-parent_req langu = sy-langu.
          IF sy-subrc <> 0.
            READ TABLE lt_e07t_ext INTO ls_e07t WITH KEY trkorr = ls_ext-parent_req.
          ENDIF.
          IF sy-subrc = 0.
            ls_ext-parent_text = ls_e07t-as4text.
          ENDIF.
        ENDIF.
        MODIFY mt_ext_occ FROM ls_ext INDEX lv_idx.
      ENDLOOP.
    ENDIF.

    SORT mt_ext_occ BY pgmid object obj_name as4date DESCENDING trkorr.
    SORT mt_ext_toc_grp BY pgmid object obj_name.
    ms_cov-ext_shown = lines( mt_ext_occ ).
  ENDMETHOD.

  METHOD format_method_index_3.
    CONSTANTS lc_b36 TYPE string VALUE '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'.
    DATA: lv_str  TYPE string,
          lv_num  TYPE i,
          lv_rem  TYPE i,
          lv_pos  TYPE i,
          lv_char TYPE string,
          lv_out  TYPE string.

    lv_str = iv_indx.
    CONDENSE lv_str.
    TRANSLATE lv_str TO UPPER CASE.
    IF lv_str IS INITIAL.
      RETURN.
    ENDIF.

    " Ja alfanumerico de 1..3 chars (ex.: 00A, 1ZZ)
    IF lv_str CO lc_b36 AND strlen( lv_str ) <= 3 AND NOT ( lv_str CO '0123456789' ).
      rv_idx3 = lv_str.
      WHILE strlen( rv_idx3 ) < 3.
        CONCATENATE '0' rv_idx3 INTO rv_idx3.
      ENDWHILE.
      RETURN.
    ENDIF.

    IF lv_str CO '0123456789'.
      lv_num = lv_str.
      IF lv_num >= 0 AND lv_num <= 999.
        rv_idx3 = |{ lv_num WIDTH = 3 PAD = '0' ALIGN = RIGHT }|.
        RETURN.
      ELSEIF lv_num > 999 AND lv_num <= 46655.
        " Indice > 999 em base 36 (3 caracteres 0-9, A-Z)
        CLEAR lv_out.
        DO 3 TIMES.
          lv_rem  = lv_num MOD 36.
          lv_num  = lv_num DIV 36.
          lv_pos  = lv_rem.
          lv_char = lc_b36+lv_pos(1).
          CONCATENATE lv_char lv_out INTO lv_out.
        ENDDO.
        rv_idx3 = lv_out.
        RETURN.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD decode_method_index_3.
    CONSTANTS lc_b36 TYPE string VALUE '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'.
    DATA: lv_str  TYPE string,
          lv_len  TYPE i,
          lv_i    TYPE i,
          lv_ch   TYPE c LENGTH 1,
          lv_pos  TYPE i.

    rv_num = -1.
    lv_str = iv_idx3.
    CONDENSE lv_str.
    TRANSLATE lv_str TO UPPER CASE.
    IF lv_str IS INITIAL OR NOT ( lv_str CO lc_b36 ).
      RETURN.
    ENDIF.

    IF lv_str CO '0123456789'.
      rv_num = lv_str.
      RETURN.
    ENDIF.

    lv_len = strlen( lv_str ).
    rv_num = 0.
    lv_i   = 0.
    WHILE lv_i < lv_len.
      lv_ch = lv_str+lv_i(1).
      FIND FIRST OCCURRENCE OF lv_ch IN lc_b36 MATCH OFFSET lv_pos.
      IF sy-subrc <> 0.
        rv_num = -1.
        RETURN.
      ENDIF.
      rv_num = rv_num * 36 + lv_pos.
      lv_i   = lv_i + 1.
    ENDWHILE.
  ENDMETHOD.

  METHOD resolve_method_from_objname.
    DATA: lv_raw      TYPE string,
          lv_cls_str  TYPE string,
          lv_mtd_str  TYPE string,
          lv_cls_eq   TYPE char30,
          lv_cls_sp   TYPE char30,
          ls_mtdkey   TYPE seocpdkey,
          lv_inc_srv  TYPE program,
          lv_indx     TYPE tmdir-methodindx,
          lv_indx_3   TYPE string,
          lv_tmp      TYPE string.

    CLEAR: ev_clsname, ev_mtdname, ev_inc_name, ev_vrs_key, ev_semantic, ev_resolved, ev_note.

    lv_raw = iv_obj_name.
    " Caso raro: E071-OBJ_NAME ja contem include CMxxx
    IF strlen( lv_raw ) >= 35 AND lv_raw+30(2) = 'CM'.
      lv_cls_str = lv_raw(30).
      REPLACE ALL OCCURRENCES OF '=' IN lv_cls_str WITH space.
      CONDENSE lv_cls_str.
      ev_clsname = lv_cls_str.
      resolve_method_from_include(
        EXPORTING
          iv_clsname  = ev_clsname
          iv_inc_name = CONV sy-repid( lv_raw )
        IMPORTING
          ev_mtdname  = ev_mtdname
          ev_vrs_key  = ev_vrs_key
          ev_semantic = ev_semantic
          ev_resolved = ev_resolved
          ev_note     = ev_note ).
      ev_inc_name = lv_raw.
      RETURN.
    ENDIF.

    IF strlen( lv_raw ) > 30.
      lv_cls_str = lv_raw(30).
      lv_mtd_str = lv_raw+30.
    ELSE.
      lv_cls_str = lv_raw.
    ENDIF.

    REPLACE ALL OCCURRENCES OF '=' IN lv_cls_str WITH space.
    CONDENSE lv_cls_str.
    CONDENSE lv_mtd_str.

    ev_clsname = lv_cls_str.
    ev_mtdname = lv_mtd_str.

    lv_cls_sp = ev_clsname.
    lv_cls_eq = ev_clsname.
    OVERLAY lv_cls_eq WITH '=============================='.

    IF ev_mtdname IS NOT INITIAL.
      ev_semantic = |{ ev_clsname }=>{ ev_mtdname }|.
      " Chave canonica no VRSD para LIMU METH: <classe 30 chars com espacos><metodo>
      CONCATENATE lv_cls_sp ev_mtdname INTO lv_tmp RESPECTING BLANKS.
      ev_vrs_key = lv_tmp.

      " 1. Resolucao padrao SAP via CL_OO_CLASSNAME_SERVICE (suporta CM001..CM999 e indices alfanumericos/base-36)
      CLEAR: ls_mtdkey, lv_inc_srv.
      ls_mtdkey-clsname = ev_clsname.
      ls_mtdkey-cpdname = ev_mtdname.
      cl_oo_classname_service=>get_method_include(
        EXPORTING
          mtdkey              = ls_mtdkey
        RECEIVING
          result              = lv_inc_srv
        EXCEPTIONS
          class_not_existing  = 1
          method_not_existing = 2
          OTHERS              = 3 ).
      IF sy-subrc = 0 AND lv_inc_srv IS NOT INITIAL.
        ev_inc_name = lv_inc_srv.
        ev_resolved = abap_true.
      ELSE.
        " 2. Fallback via TMDIR com suporte a indices alfanumericos / base-36
        SELECT SINGLE methodindx FROM tmdir
          INTO lv_indx
          WHERE classname  = ev_clsname
            AND methodname = ev_mtdname.
        IF sy-subrc = 0 AND lv_indx IS NOT INITIAL.
          lv_indx_3 = format_method_index_3( lv_indx ).
          IF lv_indx_3 IS NOT INITIAL.
            ev_inc_name = |{ lv_cls_eq }CM{ lv_indx_3 }|.
            ev_resolved = abap_true.
          ENDIF.
        ENDIF.
      ENDIF.
    ENDIF.

    IF ev_inc_name IS INITIAL.
      ev_inc_name = iv_obj_name.
      ev_resolved = abap_false.
      ev_note     = 'Include CMxxx nao resolvido via CL_OO_CLASSNAME_SERVICE/TMDIR (nao presumir inatividade ou falha; confirmar na SE24/ADT).'.
    ENDIF.
    IF ev_vrs_key IS INITIAL.
      ev_vrs_key = iv_obj_name.
    ENDIF.
    IF ev_semantic IS INITIAL.
      ev_semantic = ev_clsname.
    ENDIF.
  ENDMETHOD.

  METHOD resolve_method_from_include.
    DATA: lv_len    TYPE i,
          lv_suf3   TYPE string,
          lv_indx_i TYPE i,
          lv_indx   TYPE tmdir-methodindx,
          ls_mtdkey TYPE seocpdkey,
          lv_cls_sp TYPE char30,
          lv_tmp    TYPE string.

    CLEAR: ev_mtdname, ev_vrs_key, ev_semantic, ev_resolved, ev_note.

    " 1. Resolucao padrao SAP via CL_OO_CLASSNAME_SERVICE (suporta CM001..CM999 e base-36)
    cl_oo_classname_service=>get_method_by_include(
      EXPORTING
        incname             = CONV program( iv_inc_name )
      RECEIVING
        mtdkey              = ls_mtdkey
      EXCEPTIONS
        class_not_existing  = 1
        method_not_existing = 2
        OTHERS              = 3 ).
    IF sy-subrc = 0 AND ls_mtdkey-cpdname IS NOT INITIAL.
      ev_mtdname = ls_mtdkey-cpdname.
    ELSE.
      " 2. Fallback via TMDIR aceitando sufixo alfanumerico base-36
      lv_len = strlen( iv_inc_name ).
      IF lv_len >= 35 AND iv_inc_name+30(2) = 'CM'.
        lv_suf3 = iv_inc_name+32(3).
        CONDENSE lv_suf3.
        TRANSLATE lv_suf3 TO UPPER CASE.
        IF lv_suf3 CO '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'.
          lv_indx_i = decode_method_index_3( lv_suf3 ).
          IF lv_indx_i >= 0.
            lv_indx = lv_indx_i.
            SELECT SINGLE methodname FROM tmdir
              INTO ev_mtdname
              WHERE classname  = iv_clsname
                AND methodindx = lv_indx.
          ENDIF.
        ENDIF.
      ENDIF.
    ENDIF.

    IF ev_mtdname IS NOT INITIAL.
      lv_cls_sp = iv_clsname.
      CONCATENATE lv_cls_sp ev_mtdname INTO lv_tmp RESPECTING BLANKS.
      ev_vrs_key  = lv_tmp.
      ev_semantic = |{ iv_clsname }=>{ ev_mtdname }|.
      ev_resolved = abap_true.
    ELSE.
      ev_vrs_key  = iv_inc_name.
      ev_semantic = iv_inc_name.
      ev_resolved = abap_false.
      ev_note     = 'Include CMxxx nao resolvido via CL_OO_CLASSNAME_SERVICE/TMDIR (nao presumir inatividade ou falha; confirmar na SE24/ADT).'.
    ENDIF.
  ENDMETHOD.

  METHOD resolve_func_module.
    DATA: ls_tfdir  TYPE tfdir,
          lv_pname  TYPE string,
          lv_prefix TYPE string,
          lv_group  TYPE string,
          lv_pos    TYPE i.

    CLEAR: ev_pname, ev_inc_name, ev_found.

    SELECT SINGLE funcname pname include FROM tfdir
      INTO CORRESPONDING FIELDS OF ls_tfdir
      WHERE funcname = iv_funcname.
    IF sy-subrc <> 0 OR ls_tfdir-pname IS INITIAL.
      RETURN.
    ENDIF.

    ev_pname = ls_tfdir-pname.
    lv_pname = ls_tfdir-pname.

    IF ls_tfdir-include IS NOT INITIAL.
      IF strlen( lv_pname ) > 4 AND lv_pname(4) = 'SAPL'.
        lv_group    = lv_pname+4.
        ev_inc_name = |L{ lv_group }U{ ls_tfdir-include }|.
        ev_found    = abap_true.
        RETURN.
      ENDIF.

      FIND FIRST OCCURRENCE OF '/SAPL' IN lv_pname MATCH OFFSET lv_pos.
      IF sy-subrc = 0.
        lv_prefix   = lv_pname(lv_pos).
        lv_pos      = lv_pos + 5.
        lv_group    = lv_pname+lv_pos.
        ev_inc_name = |{ lv_prefix }/L{ lv_group }U{ ls_tfdir-include }|.
        ev_found    = abap_true.
        RETURN.
      ENDIF.
    ENDIF.

    ev_inc_name = ls_tfdir-pname.
    ev_found    = abap_true.
  ENDMETHOD.

  METHOD extract_object_diffs.
    DATA: ls_diff      TYPE ty_diff_res,
          lv_vrs_type  TYPE vrsd-objtype,
          lv_vrs_name  TYPE vrsd-objname,
          lv_alt_name  TYPE vrsd-objname,
          lv_prog_name TYPE sy-repid,
          lv_semantic  TYPE string,
          lv_clsname   TYPE seoclsname,
          lv_mtdname   TYPE seocpdname,
          lv_pattern   TYPE string,
          lt_reposrc   TYPE STANDARD TABLE OF reposrc-progname,
          lv_inc_name  TYPE reposrc-progname,
          lv_pname     TYPE tfdir-pname,
          lv_fm_found  TYPE abap_bool,
          lv_fm_obj    TYPE e071-obj_name,
          lt_tfdir     TYPE STANDARD TABLE OF tfdir,
          ls_tfdir     TYPE tfdir,
          lv_fugr_pat  TYPE string,
          lv_suffix    TYPE string,
          lv_len       TYPE i,
          lv_cls_pad   TYPE char30,
          lv_obj_str   TYPE string,
          lv_cls_inc_r TYPE abap_bool,
          lv_cls_inc_n TYPE string.

    CLEAR et_diffs.

    " Enriquecimento DDIC (quando habilitado)
    IF is_obj-ddic_supp = abap_true AND p_ddic = abap_true.
      ls_diff = extract_ddic_metadata( is_obj = is_obj ).
      APPEND ls_diff TO et_diffs.
      RETURN.
    ENDIF.

    IF is_obj-diff_supp = abap_false.
      CLEAR ls_diff.
      ls_diff-unit_name    = is_obj-obj_name.
      ls_diff-semantic_name = is_obj-obj_name.
      ls_diff-unit_type    = |{ is_obj-pgmid } { is_obj-object }|.
      ls_diff-status_label = 'Nao suportado para diff no MVP'.
      ls_diff-before_prov  = 'Nao aplicavel'.
      ls_diff-after_prov   = 'Nao aplicavel'.
      ls_diff-limit_note   = 'Objeto listado apenas no inventario (ex.: customizing, mensagens ou repositorio nao textual). Confirmar impacto manualmente no SAP.'.
      APPEND ls_diff TO et_diffs.
      RETURN.
    ENDIF.

    AUTHORITY-CHECK OBJECT 'S_DEVELOP'
      ID 'DEVCLASS' FIELD is_obj-devclass
      ID 'OBJTYPE'  FIELD is_obj-object
      ID 'OBJNAME'  FIELD is_obj-obj_name
      ID 'P_GROUP'  DUMMY
      ID 'ACTVT'    FIELD '03'.
    IF sy-subrc <> 0.
      CLEAR ls_diff.
      ls_diff-unit_name     = is_obj-obj_name.
      ls_diff-semantic_name = is_obj-obj_name.
      ls_diff-unit_type     = |{ is_obj-pgmid } { is_obj-object }|.
      ls_diff-status_label  = 'Falha de leitura / Sem autorizacao'.
      ls_diff-before_prov   = 'Indisponivel'.
      ls_diff-after_prov    = 'Indisponivel'.
      ls_diff-limit_note    = 'Sem autorizacao S_DEVELOP (ACTVT 03) para consultar o codigo.'.
      APPEND ls_diff TO et_diffs.
      RETURN.
    ENDIF.

    IF ( is_obj-pgmid = 'R3TR' AND is_obj-object = 'PROG' ) OR
       ( is_obj-pgmid = 'LIMU' AND is_obj-object = 'REPS' ).
      lv_vrs_type  = 'REPS'.
      lv_vrs_name  = is_obj-obj_name.
      lv_prog_name = is_obj-obj_name.
      ls_diff = read_vrsd_and_diff(
        iv_vrs_type   = lv_vrs_type
        iv_vrs_name   = lv_vrs_name
        iv_prog_name  = lv_prog_name
        iv_semantic   = |{ is_obj-obj_name }|
        iv_req        = is_obj-parent_req
        iv_tasks_str  = is_obj-tasks
        iv_is_deleted = is_obj-has_del_flag ).
      APPEND ls_diff TO et_diffs.
      collect_dependencies(
        is_obj        = is_obj
        iv_unit_label = ls_diff-semantic_name
        it_added_code = ls_diff-added_code ).
      collect_param_refs(
        is_obj        = is_obj
        iv_unit_label = ls_diff-semantic_name
        it_code_lines = COND #( WHEN ls_diff-is_context_only = abap_true THEN ls_diff-context_lines ELSE ls_diff-added_code )
        iv_is_context = ls_diff-is_context_only ).

    ELSEIF is_obj-pgmid = 'LIMU' AND is_obj-object = 'FUNC'.
      resolve_func_module(
        EXPORTING
          iv_funcname = is_obj-obj_name
        IMPORTING
          ev_pname    = lv_pname
          ev_inc_name = lv_prog_name
          ev_found    = lv_fm_found ).

      IF lv_fm_found = abap_false.
        CLEAR ls_diff.
        ls_diff-unit_name     = is_obj-obj_name.
        ls_diff-semantic_name = |FUNC { is_obj-obj_name }|.
        ls_diff-unit_type     = 'LIMU FUNC'.
        ls_diff-vrs_key_used  = is_obj-obj_name.
        ls_diff-before_ver    = 'NONE'.
        ls_diff-after_ver     = 'NONE'.
        IF is_obj-has_del_flag = abap_true.
          ls_diff-status_label = 'Excluido'.
          ls_diff-after_prov   = 'Modulo de funcao marcado com OBJFUNC = D e ausente em TFDIR'.
        ELSE.
          ls_diff-status_label = 'Inativo / Ausente'.
          ls_diff-after_prov   = 'Modulo de funcao nao encontrado em TFDIR'.
        ENDIF.
        ls_diff-before_prov   = 'Indisponivel'.
        ls_diff-base_quality  = 'Sem base (FM ausente em TFDIR)'.
        ls_diff-limit_note    = 'Confirmar modulo de funcao manualmente na SE37.'.
        APPEND ls_diff TO et_diffs.
      ELSE.
        lv_vrs_name = is_obj-obj_name.
        lv_alt_name = lv_prog_name.
        ls_diff = read_vrsd_and_diff(
          iv_vrs_type     = 'FUNC'
          iv_vrs_name     = lv_vrs_name
          iv_alt_vrs_name = lv_alt_name
          iv_prog_name    = lv_prog_name
          iv_semantic     = |FUNC { is_obj-obj_name }|
          iv_req          = is_obj-parent_req
          iv_tasks_str    = is_obj-tasks
          iv_is_deleted   = is_obj-has_del_flag ).
        APPEND ls_diff TO et_diffs.
        collect_dependencies(
          is_obj        = is_obj
          iv_unit_label = ls_diff-semantic_name
          it_added_code = ls_diff-added_code ).
        collect_param_refs(
          is_obj        = is_obj
          iv_unit_label = ls_diff-semantic_name
          it_code_lines = COND #( WHEN ls_diff-is_context_only = abap_true THEN ls_diff-context_lines ELSE ls_diff-added_code )
          iv_is_context = ls_diff-is_context_only ).
      ENDIF.

    ELSEIF is_obj-pgmid = 'R3TR' AND is_obj-object = 'FUGR'.
      lv_obj_str = is_obj-obj_name.
      CONDENSE lv_obj_str.
      IF strlen( lv_obj_str ) > 0 AND lv_obj_str(1) = '/'.
        FIND FIRST OCCURRENCE OF '/' IN lv_obj_str+1 MATCH OFFSET lv_len.
        IF sy-subrc = 0.
          lv_len = lv_len + 2.
          lv_fugr_pat = |{ lv_obj_str(lv_len) }SAPL{ lv_obj_str+lv_len }|.
        ELSE.
          lv_fugr_pat = |SAPL{ lv_obj_str }|.
        ENDIF.
      ELSE.
        lv_fugr_pat = |SAPL{ lv_obj_str }|.
      ENDIF.

      SELECT funcname pname include FROM tfdir
        INTO CORRESPONDING FIELDS OF TABLE lt_tfdir
        WHERE pname = lv_fugr_pat.

      IF lt_tfdir IS INITIAL.
        CLEAR ls_diff.
        ls_diff-unit_name     = is_obj-obj_name.
        ls_diff-semantic_name = |FUGR { is_obj-obj_name }|.
        ls_diff-unit_type     = 'R3TR FUGR'.
        ls_diff-vrs_key_used  = is_obj-obj_name.
        ls_diff-before_ver    = 'NONE'.
        ls_diff-after_ver     = 'NONE'.
        ls_diff-status_label  = 'Nao suportado para diff no MVP'.
        ls_diff-before_prov   = 'Indisponivel'.
        ls_diff-after_prov    = 'Nenhum modulo de funcao encontrado em TFDIR para este grupo'.
        ls_diff-base_quality  = 'Sem cobertura automatica (verificar SE80)'.
        ls_diff-limit_note    = 'Includes auxiliares (TOP, Fxx, Oxx, Ixx) nao sao comparados automaticamente no MVP.'.
        APPEND ls_diff TO et_diffs.
      ELSE.
        SORT lt_tfdir BY funcname.
        LOOP AT lt_tfdir INTO ls_tfdir.
          lv_fm_obj   = ls_tfdir-funcname.
          lv_vrs_name = ls_tfdir-funcname.
          resolve_func_module(
            EXPORTING
              iv_funcname = lv_fm_obj
            IMPORTING
              ev_pname    = lv_pname
              ev_inc_name = lv_prog_name
              ev_found    = lv_fm_found ).
          IF lv_fm_found = abap_false.
            CONTINUE.
          ENDIF.
          lv_alt_name = lv_prog_name.
          ls_diff = read_vrsd_and_diff(
            iv_vrs_type     = 'FUNC'
            iv_vrs_name     = lv_vrs_name
            iv_alt_vrs_name = lv_alt_name
            iv_prog_name    = lv_prog_name
            iv_semantic     = |FUNC { ls_tfdir-funcname }|
            iv_req          = is_obj-parent_req
            iv_tasks_str    = is_obj-tasks
            iv_is_deleted   = is_obj-has_del_flag ).
          IF ls_diff-lines_added > 0
             OR ls_diff-lines_removed > 0
             OR ls_diff-is_context_only = abap_true
             OR ls_diff-status_label <> 'Sem diferencas'.
            APPEND ls_diff TO et_diffs.
            collect_dependencies(
              is_obj        = is_obj
              iv_unit_label = ls_diff-semantic_name
              it_added_code = ls_diff-added_code ).
            collect_param_refs(
              is_obj        = is_obj
              iv_unit_label = ls_diff-semantic_name
              it_code_lines = COND #( WHEN ls_diff-is_context_only = abap_true THEN ls_diff-context_lines ELSE ls_diff-added_code )
              iv_is_context = ls_diff-is_context_only ).
          ENDIF.
        ENDLOOP.
      ENDIF.

    ELSEIF is_obj-pgmid = 'LIMU' AND is_obj-object = 'METH'.
      DATA: lv_meth_resolved TYPE abap_bool,
            lv_meth_note     TYPE string.
      resolve_method_from_objname(
        EXPORTING
          iv_obj_name = is_obj-obj_name
        IMPORTING
          ev_clsname  = lv_clsname
          ev_mtdname  = lv_mtdname
          ev_inc_name = lv_prog_name
          ev_vrs_key  = lv_vrs_name
          ev_semantic = lv_semantic
          ev_resolved = lv_meth_resolved
          ev_note     = lv_meth_note ).

      lv_alt_name = lv_prog_name.
      ls_diff = read_vrsd_and_diff(
        iv_vrs_type     = 'METH'
        iv_vrs_name     = lv_vrs_name
        iv_alt_vrs_name = lv_alt_name
        iv_prog_name    = lv_prog_name
        iv_semantic     = lv_semantic
        iv_req          = is_obj-parent_req
        iv_tasks_str    = is_obj-tasks
        iv_is_deleted   = is_obj-has_del_flag
        iv_inc_resolved = lv_meth_resolved
        iv_res_note     = lv_meth_note ).
      APPEND ls_diff TO et_diffs.
      collect_dependencies(
        is_obj        = is_obj
        iv_unit_label = ls_diff-semantic_name
        it_added_code = ls_diff-added_code ).
      collect_param_refs(
        is_obj        = is_obj
        iv_unit_label = ls_diff-semantic_name
        it_code_lines = COND #( WHEN ls_diff-is_context_only = abap_true THEN ls_diff-context_lines ELSE ls_diff-added_code )
        iv_is_context = ls_diff-is_context_only ).

    ELSEIF is_obj-pgmid = 'LIMU' AND
           ( is_obj-object = 'CPUB' OR is_obj-object = 'CPRI' OR
             is_obj-object = 'CPRO' OR is_obj-object = 'CLSD' ).
      lv_obj_str = is_obj-obj_name.
      REPLACE ALL OCCURRENCES OF '=' IN lv_obj_str WITH space.
      CONDENSE lv_obj_str.
      lv_cls_pad = lv_obj_str.
      OVERLAY lv_cls_pad WITH '=============================='.

      CASE is_obj-object.
        WHEN 'CPUB'. lv_prog_name = |{ lv_cls_pad }CU|. lv_semantic = |{ lv_obj_str } (PUBLIC SECTION)|.
        WHEN 'CPRI'. lv_prog_name = |{ lv_cls_pad }CI|. lv_semantic = |{ lv_obj_str } (PRIVATE SECTION)|.
        WHEN 'CPRO'. lv_prog_name = |{ lv_cls_pad }CO|. lv_semantic = |{ lv_obj_str } (PROTECTED SECTION)|.
        WHEN 'CLSD'. lv_prog_name = |{ lv_cls_pad }CS|. lv_semantic = |{ lv_obj_str } (CLASS DEFINITION)|.
      ENDCASE.

      lv_vrs_type = is_obj-object.
      lv_vrs_name = lv_obj_str.
      lv_alt_name = lv_prog_name.
      ls_diff = read_vrsd_and_diff(
        iv_vrs_type     = lv_vrs_type
        iv_vrs_name     = lv_vrs_name
        iv_alt_vrs_name = lv_alt_name
        iv_prog_name    = lv_prog_name
        iv_semantic     = lv_semantic
        iv_req          = is_obj-parent_req
        iv_tasks_str    = is_obj-tasks
        iv_is_deleted   = is_obj-has_del_flag ).
      APPEND ls_diff TO et_diffs.
      collect_dependencies(
        is_obj        = is_obj
        iv_unit_label = ls_diff-semantic_name
        it_added_code = ls_diff-added_code ).
      collect_param_refs(
        is_obj        = is_obj
        iv_unit_label = ls_diff-semantic_name
        it_code_lines = COND #( WHEN ls_diff-is_context_only = abap_true THEN ls_diff-context_lines ELSE ls_diff-added_code )
        iv_is_context = ls_diff-is_context_only ).

    ELSEIF is_obj-pgmid = 'R3TR' AND is_obj-object = 'CLAS'.
      lv_clsname = is_obj-obj_name.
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
        ls_diff-unit_name     = is_obj-obj_name.
        ls_diff-semantic_name = is_obj-obj_name.
        ls_diff-unit_type     = 'R3TR CLAS'.
        IF is_obj-has_del_flag = abap_true.
          ls_diff-status_label = 'Excluido'.
          ls_diff-after_prov   = 'Classe marcada com OBJFUNC = D e sem includes ativos'.
        ELSE.
          ls_diff-status_label = 'Inativo / Ausente'.
          ls_diff-after_prov   = 'Nenhum include ativo encontrado em REPOSRC'.
        ENDIF.
        ls_diff-before_prov   = 'Indisponivel'.
        ls_diff-limit_note    = 'Verificar classe manualmente na SE24/ADT.'.
        APPEND ls_diff TO et_diffs.
      ELSE.
        SORT lt_reposrc.
        LOOP AT lt_reposrc INTO lv_inc_name.
          lv_len = strlen( lv_inc_name ).
          IF lv_len < 32.
            CONTINUE.
          ENDIF.
          lv_suffix = lv_inc_name+30(2).
          CLEAR: lv_vrs_name, lv_alt_name, lv_semantic, lv_mtdname, lv_cls_inc_n.
          lv_cls_inc_r = abap_true.
          CASE lv_suffix.
            WHEN 'CU'.
              lv_vrs_type = 'CPUB'.
              lv_vrs_name = lv_clsname.
              lv_alt_name = lv_inc_name.
              lv_semantic = |{ lv_clsname } (PUBLIC SECTION)|.
            WHEN 'CI'.
              lv_vrs_type = 'CPRI'.
              lv_vrs_name = lv_clsname.
              lv_alt_name = lv_inc_name.
              lv_semantic = |{ lv_clsname } (PRIVATE SECTION)|.
            WHEN 'CO'.
              lv_vrs_type = 'CPRO'.
              lv_vrs_name = lv_clsname.
              lv_alt_name = lv_inc_name.
              lv_semantic = |{ lv_clsname } (PROTECTED SECTION)|.
            WHEN 'CM'.
              lv_vrs_type = 'METH'.
              resolve_method_from_include(
                EXPORTING
                  iv_clsname  = lv_clsname
                  iv_inc_name = lv_inc_name
                IMPORTING
                  ev_mtdname  = lv_mtdname
                  ev_vrs_key  = lv_vrs_name
                  ev_semantic = lv_semantic
                  ev_resolved = lv_cls_inc_r
                  ev_note     = lv_cls_inc_n ).
              lv_alt_name = lv_inc_name.
            WHEN OTHERS.
              CONTINUE.
          ENDCASE.

          ls_diff = read_vrsd_and_diff(
            iv_vrs_type     = lv_vrs_type
            iv_vrs_name     = lv_vrs_name
            iv_alt_vrs_name = lv_alt_name
            iv_prog_name    = lv_inc_name
            iv_semantic     = lv_semantic
            iv_req          = is_obj-parent_req
            iv_tasks_str    = is_obj-tasks
            iv_is_deleted   = is_obj-has_del_flag
            iv_inc_resolved = lv_cls_inc_r
            iv_res_note     = lv_cls_inc_n ).

          " Para R3TR CLAS, inclui secoes com mudanca, sem base ou problema,
          " e preserva todos os includes CMxxx existentes (incluindo CM00A..CM00K)
          " mesmo sem diferencas ou sem resolucao semantica.
          IF lv_suffix = 'CM'
             OR lv_cls_inc_r = abap_false
             OR ls_diff-lines_added > 0
             OR ls_diff-lines_removed > 0
             OR ls_diff-is_context_only = abap_true
             OR ls_diff-status_label <> 'Sem diferencas'.
            APPEND ls_diff TO et_diffs.
            collect_dependencies(
              is_obj        = is_obj
              iv_unit_label = ls_diff-semantic_name
              it_added_code = ls_diff-added_code ).
            collect_param_refs(
              is_obj        = is_obj
              iv_unit_label = ls_diff-semantic_name
              it_code_lines = COND #( WHEN ls_diff-is_context_only = abap_true THEN ls_diff-context_lines ELSE ls_diff-added_code )
              iv_is_context = ls_diff-is_context_only ).
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD extract_ddic_metadata.
    DATA: ls_dd02l   TYPE dd02l,
          ls_dd02t   TYPE dd02t,
          lt_dd03l   TYPE STANDARD TABLE OF dd03l,
          ls_dd03l   TYPE dd03l,
          ls_dd04l   TYPE dd04l,
          ls_dd04t   TYPE dd04t,
          ls_dd01l   TYPE dd01l,
          ls_dd01t   TYPE dd01t,
          lt_vrsd    TYPE STANDARD TABLE OF vrsd,
          ls_vrsd    TYPE vrsd,
          ls_hist    TYPE ty_vrs_hist,
          lv_vrs_typ TYPE vrsd-objtype,
          lv_cnt     TYPE i,
          lv_line    TYPE string,
          lv_key_str TYPE string.

    CLEAR rs_res.
    rs_res-unit_name     = is_obj-obj_name.
    rs_res-semantic_name = is_obj-obj_name.
    rs_res-unit_type     = |{ is_obj-pgmid } { is_obj-object }|.
    rs_res-vrs_key_used  = is_obj-obj_name.
    rs_res-before_ver    = 'UNSUPPORTED'.
    rs_res-after_ver     = 'ACTIVE'.
    rs_res-base_quality  = 'Metadados ativos DDIC (sem diff estrutural na origem; compare opcionalmente com export do destino)'.
    rs_res-before_prov   = 'Comparacao estrutural DDIC completa nao disponivel no MVP (apenas metadados ativos e historico VRSD)'.

    CASE is_obj-object.
      WHEN 'TABL' OR 'TABD'.
        lv_vrs_typ = 'TABD'.
        SELECT SINGLE * FROM dd02l INTO ls_dd02l
          WHERE tabname = is_obj-obj_name AND as4local = 'A'.
        IF sy-subrc <> 0.
          IF is_obj-has_del_flag = abap_true.
            rs_res-status_label = 'Excluido'.
          ELSE.
            rs_res-status_label = 'Inativo / Ausente'.
          ENDIF.
          rs_res-after_prov = 'Tabela/estrutura ativa nao encontrada em DD02L'.
          RETURN.
        ENDIF.
        SELECT SINGLE * FROM dd02t INTO ls_dd02t
          WHERE tabname = is_obj-obj_name AND ddlanguage = sy-langu AND as4local = 'A'.
        rs_res-after_prov   = |Metadados ativos em DD02L/DD03L (Classe: { ls_dd02l-tabclass }, { escape_md( ls_dd02t-ddtext ) })|.
        rs_res-status_label = 'DDIC enriquecido (metadados ativos)'.

        SELECT * FROM dd03l INTO TABLE lt_dd03l
          WHERE tabname = is_obj-obj_name AND as4local = 'A'.
        SORT lt_dd03l BY position.

        APPEND '| Pos | Campo | Chave | Elemento de Dados | Tipo | Tam | Dec | Descricao |' TO rs_res-ddic_lines.
        APPEND '|---|---|---|---|---|---|---|---|' TO rs_res-ddic_lines.
        LOOP AT lt_dd03l INTO ls_dd03l.
          lv_cnt = lv_cnt + 1.
          IF lv_cnt > gc_max_ddic_flds.
            rs_res-truncated  = abap_true.
            rs_res-limit_note = |Lista de campos DDIC truncada em { gc_max_ddic_flds } campos.|.
            EXIT.
          ENDIF.
          CLEAR ls_dd04t.
          IF ls_dd03l-rollname IS NOT INITIAL.
            SELECT SINGLE * FROM dd04t INTO ls_dd04t
              WHERE rollname = ls_dd03l-rollname AND ddlanguage = sy-langu AND as4local = 'A'.
          ENDIF.
          IF ls_dd03l-keyflag = 'X'.
            lv_key_str = 'X'.
          ELSE.
            lv_key_str = ''.
          ENDIF.
          lv_line = |\| { ls_dd03l-position } \| { ls_dd03l-fieldname } \| { lv_key_str } \| { ls_dd03l-rollname } \| { ls_dd03l-datatype } \| { ls_dd03l-leng } \| { ls_dd03l-decimals } \| { escape_md( ls_dd04t-scrtext_m ) } \||.
          APPEND lv_line TO rs_res-ddic_lines.
        ENDLOOP.

      WHEN 'DTEL' OR 'DTED'.
        lv_vrs_typ = 'DTED'.
        SELECT SINGLE * FROM dd04l INTO ls_dd04l
          WHERE rollname = is_obj-obj_name AND as4local = 'A'.
        IF sy-subrc <> 0.
          rs_res-status_label = COND #( WHEN is_obj-has_del_flag = abap_true THEN 'Excluido' ELSE 'Inativo / Ausente' ).
          rs_res-after_prov   = 'Elemento de dados ativo nao encontrado em DD04L'.
          RETURN.
        ENDIF.
        SELECT SINGLE * FROM dd04t INTO ls_dd04t
          WHERE rollname = is_obj-obj_name AND ddlanguage = sy-langu AND as4local = 'A'.
        rs_res-status_label = 'DDIC enriquecido (metadados ativos)'.
        rs_res-after_prov   = |Metadados ativos em DD04L/DD04T (Dominio: { ls_dd04l-domname }, Tipo: { ls_dd04l-datatype }, Tam: { ls_dd04l-leng })|.
        APPEND |- **Descricao**: { escape_md( ls_dd04t-ddtext ) }| TO rs_res-ddic_lines.
        APPEND |- **Labels**: `{ escape_md( ls_dd04t-scrtext_s ) }` / `{ escape_md( ls_dd04t-scrtext_m ) }` / `{ escape_md( ls_dd04t-scrtext_l ) }`| TO rs_res-ddic_lines.

      WHEN 'DOMA' OR 'DOMD'.
        lv_vrs_typ = 'DOMD'.
        SELECT SINGLE * FROM dd01l INTO ls_dd01l
          WHERE domname = is_obj-obj_name AND as4local = 'A'.
        IF sy-subrc <> 0.
          rs_res-status_label = COND #( WHEN is_obj-has_del_flag = abap_true THEN 'Excluido' ELSE 'Inativo / Ausente' ).
          rs_res-after_prov   = 'Dominio ativo nao encontrado em DD01L'.
          RETURN.
        ENDIF.
        SELECT SINGLE * FROM dd01t INTO ls_dd01t
          WHERE domname = is_obj-obj_name AND ddlanguage = sy-langu AND as4local = 'A'.
        rs_res-status_label = 'DDIC enriquecido (metadados ativos)'.
        rs_res-after_prov   = |Metadados ativos em DD01L/DD01T (Tipo: { ls_dd01l-datatype }, Tam: { ls_dd01l-leng }, Dec: { ls_dd01l-decimals })|.
        APPEND |- **Descricao**: { escape_md( ls_dd01t-ddtext ) }| TO rs_res-ddic_lines.
        APPEND |- **Tabela de valores**: `{ ls_dd01l-entitytab }` / **Case sensitive**: `{ ls_dd01l-lowercase }`| TO rs_res-ddic_lines.
    ENDCASE.

    " Historico VRSD para o objeto DDIC
    IF lv_vrs_typ IS NOT INITIAL.
      SELECT * FROM vrsd INTO TABLE lt_vrsd
        WHERE objtype = lv_vrs_typ
          AND objname = is_obj-obj_name
        ORDER BY versno DESCENDING.
      DELETE lt_vrsd WHERE versno = '00000'.
      CLEAR lv_cnt.
      LOOP AT lt_vrsd INTO ls_vrsd.
        lv_cnt = lv_cnt + 1.
        IF lv_cnt > gc_max_vrs_hist.
          EXIT.
        ENDIF.
        CLEAR ls_hist.
        ls_hist-versno  = ls_vrsd-versno.
        ls_hist-korrnum = ls_vrsd-korrnum.
        ls_hist-author  = ls_vrsd-author.
        ls_hist-datum   = ls_vrsd-datum.
        ls_hist-zeit    = ls_vrsd-zeit.
        APPEND ls_hist TO rs_res-vrs_history.
      ENDLOOP.
    ENDIF.
  ENDMETHOD.

  METHOD read_vrsd_and_diff.
    DATA: lt_vrsd       TYPE STANDARD TABLE OF vrsd,
          ls_vrsd       TYPE vrsd,
          ls_vrsd_cur   TYPE vrsd,
          ls_vrsd_prev  TYPE vrsd,
          ls_hist       TYPE ty_vrs_hist,
          lv_found_cur  TYPE abap_bool,
          lv_key_used   TYPE vrsd-objname,
          lv_hist_cnt   TYPE i,
          lv_match_req  TYPE abap_bool,
          lt_before     TYPE STANDARD TABLE OF abaptxt255,
          lt_after      TYPE STANDARD TABLE OF abaptxt255,
          lt_trdir      TYPE STANDARD TABLE OF trdir,
          lv_rc         TYPE sy-subrc.

    CLEAR rs_res.
    rs_res-unit_name     = iv_prog_name.
    rs_res-semantic_name = COND #( WHEN iv_semantic IS NOT INITIAL THEN iv_semantic ELSE iv_prog_name ).
    rs_res-unit_type     = iv_vrs_type.
    rs_res-code_format   = 'diff'.
    lv_key_used          = iv_vrs_name.

    SELECT * FROM vrsd
      INTO TABLE lt_vrsd
      WHERE objtype = iv_vrs_type
        AND objname = iv_vrs_name
      ORDER BY versno DESCENDING.

    " Fallback de chave VRSD (ex.: include CMxxx ou secao CU/CI/CO)
    IF lt_vrsd IS INITIAL AND iv_alt_vrs_name IS NOT INITIAL AND iv_alt_vrs_name <> iv_vrs_name.
      SELECT * FROM vrsd
        INTO TABLE lt_vrsd
        WHERE objtype = iv_vrs_type
          AND objname = iv_alt_vrs_name
        ORDER BY versno DESCENDING.
      IF lt_vrsd IS NOT INITIAL.
        lv_key_used = iv_alt_vrs_name.
      ENDIF.
    ENDIF.

    DELETE lt_vrsd WHERE versno = '00000'.
    rs_res-vrs_key_used = lv_key_used.

    " Registra historico recente VRSD (datas, autores e requests)
    LOOP AT lt_vrsd INTO ls_vrsd.
      lv_hist_cnt = lv_hist_cnt + 1.
      IF lv_hist_cnt > gc_max_vrs_hist.
        EXIT.
      ENDIF.
      CLEAR ls_hist.
      ls_hist-versno  = ls_vrsd-versno.
      ls_hist-korrnum = ls_vrsd-korrnum.
      ls_hist-author  = ls_vrsd-author.
      ls_hist-datum   = ls_vrsd-datum.
      ls_hist-zeit    = ls_vrsd-zeit.
      APPEND ls_hist TO rs_res-vrs_history.
    ENDLOOP.

    LOOP AT lt_vrsd INTO ls_vrsd.
      lv_match_req = abap_false.
      IF ls_vrsd-korrnum = iv_req.
        lv_match_req = abap_true.
      ELSEIF ls_vrsd-korrnum IS NOT INITIAL AND iv_tasks_str CS ls_vrsd-korrnum.
        lv_match_req = abap_true.
      ENDIF.

      IF lv_match_req = abap_true.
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

    " Caso 1: Request nao encontrada no VRSD (pode estar modificavel ou sem versao gravada)
    IF lv_found_cur = abap_false.
      READ REPORT iv_prog_name INTO lt_after STATE 'A'.
      IF sy-subrc <> 0.
        IF iv_is_deleted = abap_true.
          rs_res-status_label = 'Excluido'.
          rs_res-after_prov   = 'Objeto marcado com OBJFUNC = D e ausente no codigo ativo'.
          rs_res-before_prov  = 'Indisponivel'.
          rs_res-limit_note   = 'Confirmar exclusao e dependencias no sistema de destino.'.
        ELSEIF iv_inc_resolved = abap_false.
          rs_res-status_label = 'Inconclusiva'.
          rs_res-after_prov   = 'Resolucao do include CMxxx indisponivel (nao presumir inatividade ou falha)'.
          rs_res-before_prov  = 'Indisponivel'.
          rs_res-limit_note   = COND #( WHEN iv_res_note IS NOT INITIAL
                                        THEN iv_res_note
                                        ELSE 'Include CMxxx nao resolvido; confirmar manualmente na SE24/ADT.' ).
        ELSE.
          rs_res-status_label = 'Inativo / Ausente'.
          rs_res-after_prov   = 'Codigo ativo nao encontrado em REPOSRC'.
          rs_res-before_prov  = 'Indisponivel'.
          rs_res-limit_note   = 'Objeto ausente ou inativo no sistema de origem. Confirmar na SE80/SE38/SE24.'.
        ENDIF.
        RETURN.
      ENDIF.

      rs_res-after_ver  = 'ACTIVE'.
      rs_res-after_prov = |Versao ativa atual em { sy-sysid } (REPOSRC; pode incluir alteracoes posteriores)|.

      READ TABLE lt_vrsd INTO ls_vrsd_prev INDEX 1.
      IF sy-subrc = 0.
        CALL FUNCTION 'SVRS_GET_REPS_FROM_OBJECT'
          EXPORTING
            object_name = lv_key_used
            object_type = iv_vrs_type
            versno      = ls_vrsd_prev-versno
          TABLES
            repos_tab   = lt_before
            trdir_tab   = lt_trdir
          EXCEPTIONS
            no_version  = 1
            OTHERS      = 2.
        IF sy-subrc = 0.
          rs_res-before_ver   = ls_vrsd_prev-versno.
          rs_res-before_prov  = |VRSD versno { ls_vrsd_prev-versno } (req { ls_vrsd_prev-korrnum }, { ls_vrsd_prev-datum DATE = ISO }; pode diferir de PRD)|.
          rs_res-base_quality = get_base_quality_text( iv_korrnum = ls_vrsd_prev-korrnum iv_fallback = abap_true ).
          rs_res-status_label = 'Comparado (com ressalvas)'.
        ELSE.
          rs_res-before_prov  = |Falha ao ler VRSD versno { ls_vrsd_prev-versno }|.
          rs_res-base_quality = 'Indisponivel (falha ao ler VRSD)'.
          rs_res-status_label = 'Falha de leitura / Sem autorizacao'.
          rs_res-limit_note   = 'Nao foi possivel recuperar a versao anterior no VRSD.'.
          RETURN.
        ENDIF.
      ELSE.
        " Sem base no VRSD: exporta codigo ativo como contexto SEM prefixo '+'
        rs_res-before_ver      = 'NONE'.
        rs_res-before_prov     = 'Nenhuma versao anterior encontrada no VRSD'.
        rs_res-base_quality    = get_base_quality_text( iv_korrnum = space iv_no_base = abap_true ).
        rs_res-status_label    = 'Sem base anterior (contexto ativo)'.
        rs_res-is_context_only = abap_true.
        rs_res-code_format     = 'abap'.
        copy_context_lines(
          EXPORTING it_source    = lt_after
          IMPORTING et_context   = rs_res-context_lines
                    ev_truncated = rs_res-truncated ).
        rs_res-limit_note = 'Codigo ativo exportado como contexto (sem prefixo +) por ausencia de versao base no VRSD. Confirmar se o objeto ja existe no destino.'.
        IF iv_inc_resolved = abap_false.
          rs_res-limit_note = rs_res-limit_note && ` ` && COND #( WHEN iv_res_note IS NOT INITIAL
                                                                   THEN iv_res_note
                                                                   ELSE 'Include CMxxx nao resolvido; confirmar manualmente na SE24/ADT.' ).
        ENDIF.
        IF rs_res-truncated = abap_true.
          rs_res-limit_note = rs_res-limit_note && | Truncado em { p_maxln } linhas (P_MAXLN).|.
        ENDIF.
        RETURN.
      ENDIF.

    " Caso 2: Versao da request encontrada no VRSD
    ELSE.
      CALL FUNCTION 'SVRS_GET_REPS_FROM_OBJECT'
        EXPORTING
          object_name = lv_key_used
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
          rs_res-status_label = 'Falha de leitura / Sem autorizacao'.
          rs_res-limit_note   = 'Versao historica VRSD e codigo ativo indisponiveis.'.
          RETURN.
        ENDIF.
        rs_res-after_ver  = 'ACTIVE'.
        rs_res-after_prov = |Versao ativa atual (fallback; VRSD { ls_vrsd_cur-versno } indisponivel)|.
      ELSE.
        rs_res-after_ver  = ls_vrsd_cur-versno.
        rs_res-after_prov = |VRSD versno { ls_vrsd_cur-versno } (req { ls_vrsd_cur-korrnum }, { ls_vrsd_cur-datum DATE = ISO })|.
      ENDIF.

      IF ls_vrsd_prev IS NOT INITIAL.
        CALL FUNCTION 'SVRS_GET_REPS_FROM_OBJECT'
          EXPORTING
            object_name = lv_key_used
            object_type = iv_vrs_type
            versno      = ls_vrsd_prev-versno
          TABLES
            repos_tab   = lt_before
            trdir_tab   = lt_trdir
          EXCEPTIONS
            no_version  = 1
            OTHERS      = 2.
        IF sy-subrc = 0.
          rs_res-before_ver   = ls_vrsd_prev-versno.
          rs_res-before_prov  = |VRSD versno { ls_vrsd_prev-versno } (req { ls_vrsd_prev-korrnum }, { ls_vrsd_prev-datum DATE = ISO }; pode diferir de PRD)|.
          rs_res-base_quality = get_base_quality_text( iv_korrnum = ls_vrsd_prev-korrnum iv_fallback = COND #( WHEN lv_rc <> 0 THEN abap_true ELSE abap_false ) ).
          rs_res-status_label = 'Comparado'.
        ELSE.
          rs_res-before_prov  = |Falha ao ler VRSD versno { ls_vrsd_prev-versno }|.
          rs_res-base_quality = 'Indisponivel (falha ao ler VRSD)'.
          rs_res-status_label = 'Falha de leitura / Sem autorizacao'.
          rs_res-limit_note   = 'Nao foi possivel recuperar a versao anterior no VRSD.'.
          RETURN.
        ENDIF.
      ELSE.
        " Uma unica versao nao comprova criacao.
        rs_res-before_ver      = 'NONE'.
        rs_res-before_prov     = 'Nenhuma versao anterior no VRSD (unica versao registrada nesta request/task)'.
        rs_res-base_quality    = get_base_quality_text( iv_korrnum = ls_vrsd_cur-korrnum iv_no_base = abap_true ).
        rs_res-status_label    = 'Sem base anterior (contexto ativo)'.
        rs_res-is_context_only = abap_true.
        rs_res-code_format     = 'abap'.
        copy_context_lines(
          EXPORTING it_source    = lt_after
          IMPORTING et_context   = rs_res-context_lines
                    ev_truncated = rs_res-truncated ).
        rs_res-limit_note = 'Sem base para atribuir adicoes. Verificar existencia no destino.'.
        IF rs_res-truncated = abap_true.
          rs_res-limit_note = |Conteudo inicial truncado em { p_maxln } linhas conforme parametro P_MAXLN.|.
        ENDIF.
        RETURN.
      ENDIF.
    ENDIF.

    lcl_diff_engine=>compute_diff(
      EXPORTING
        it_before        = lt_before
        it_after         = lt_after
        iv_max_lines     = p_maxln
        iv_context_lines = gc_ctx_lines
      IMPORTING
        et_diff_lines    = rs_res-diff_lines
        et_added_code    = rs_res-added_code
        ev_added         = rs_res-lines_added
        ev_removed       = rs_res-lines_removed
        ev_truncated     = rs_res-truncated ).

    IF rs_res-lines_added = 0 AND rs_res-lines_removed = 0.
      rs_res-status_label = 'Sem diferencas'.
    ENDIF.

    IF rs_res-truncated = abap_true.
      rs_res-limit_note = |Diff truncado em { p_maxln } linhas conforme parametro P_MAXLN.|.
    ENDIF.
  ENDMETHOD.

  METHOD copy_context_lines.
    DATA: lv_line TYPE string,
          lv_cnt  TYPE i.

    CLEAR: et_context, ev_truncated.
    LOOP AT it_source INTO lv_line.
      IF lv_cnt >= p_maxln.
        ev_truncated = abap_true.
        EXIT.
      ENDIF.
      APPEND lv_line TO et_context.
      lv_cnt = lv_cnt + 1.
    ENDLOOP.
  ENDMETHOD.

  METHOD collect_dependencies.
    DATA: lv_code     TYPE string,
          lv_upper    TYPE string,
          ls_other    TYPE ty_obj_item,
          ls_dep      TYPE ty_dep_ref,
          lv_needle   TYPE string,
          lv_pattern  TYPE string.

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
        " Ignora sufixo interno ====CMxxx para busca por nome de classe/objeto
        SPLIT lv_needle AT '=' INTO lv_needle lv_pattern.
        CONDENSE lv_needle.
        IF strlen( lv_needle ) < 4.
          CONTINUE.
        ENDIF.

        IF lv_upper CS lv_needle.
          CLEAR ls_dep.
          ls_dep-source_req  = is_obj-parent_req.
          ls_dep-source_obj  = |{ is_obj-pgmid } { is_obj-object } { iv_unit_label }|.
          ls_dep-target_obj  = |{ ls_other-pgmid } { ls_other-object } { ls_other-obj_name }|.
          ls_dep-ref_type    = 'Referencia textual no codigo novo/adicionado'.
          ls_dep-target_reqs = ls_other-parent_req.
          READ TABLE mt_deps WITH KEY source_req  = ls_dep-source_req
                                      target_obj  = ls_dep-target_obj
                                      target_reqs = ls_dep-target_reqs
                             TRANSPORTING NO FIELDS.
          IF sy-subrc <> 0.
            APPEND ls_dep TO mt_deps.
          ENDIF.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD collect_param_refs.
    DATA: lv_code     TYPE string,
          lv_clean    TYPE string,
          lv_stmt     TYPE string,
          lv_upper    TYPE string,
          lv_sub      TYPE string,
          lv_ev       TYPE string,
          ls_ref      TYPE ty_param_ref,
          lt_stmts    TYPE ty_str_tab,
          lv_q_pos    TYPE i,
          lv_in_q     TYPE abap_bool,
          lv_i        TYPE i,
          lv_len      TYPE i,
          lv_ch       TYPE c LENGTH 1.

    IF it_code_lines IS INITIAL.
      RETURN.
    ENDIF.

    lv_ev = COND #( WHEN iv_is_context = abap_true
                    THEN 'Contexto ativo (sem base anterior - hipotese)'
                    ELSE 'Trecho adicionado no diff (hipotese)' ).

    " Reconstroi sentencas multilinha (ignorando comentarios * e " fora de literais)
    CLEAR lv_stmt.
    LOOP AT it_code_lines INTO lv_code.
      lv_clean = lv_code.
      SHIFT lv_clean LEFT DELETING LEADING space.
      IF lv_clean IS INITIAL OR lv_clean(1) = '*' OR lv_clean(1) = '"'.
        CONTINUE.
      ENDIF.

      " Remove comentario inline " apenas fora de aspas simples
      lv_len  = strlen( lv_clean ).
      lv_in_q = abap_false.
      lv_q_pos = -1.
      lv_i = 0.
      WHILE lv_i < lv_len.
        lv_ch = lv_clean+lv_i(1).
        IF lv_ch = ''''.
          IF lv_in_q = abap_true.
            lv_in_q = abap_false.
          ELSE.
            lv_in_q = abap_true.
          ENDIF.
        ELSEIF lv_ch = '"' AND lv_in_q = abap_false.
          lv_q_pos = lv_i.
          EXIT.
        ENDIF.
        lv_i = lv_i + 1.
      ENDWHILE.
      IF lv_q_pos >= 0.
        lv_clean = lv_clean(lv_q_pos).
      ENDIF.
      CONDENSE lv_clean.
      IF lv_clean IS INITIAL.
        CONTINUE.
      ENDIF.

      IF lv_stmt IS INITIAL.
        lv_stmt = lv_clean.
      ELSE.
        CONCATENATE lv_stmt ' ' lv_clean INTO lv_stmt.
      ENDIF.

      IF lv_clean CS '.'.
        APPEND lv_stmt TO lt_stmts.
        CLEAR lv_stmt.
      ENDIF.
    ENDLOOP.
    IF lv_stmt IS NOT INITIAL.
      APPEND lv_stmt TO lt_stmts.
    ENDIF.

    LOOP AT lt_stmts INTO lv_stmt.
      lv_upper = lv_stmt.
      TRANSLATE lv_upper TO UPPER CASE.

      " CONSTANTS tipadas (ex.: TYPE arbcig_tvarv-name VALUE 'Z...', TYPE tvarvc-name, TYPE rvari_vnam)
      CLEAR lv_sub.
      FIND FIRST OCCURRENCE OF REGEX
        'TYPE[[:space:]]+(ARBCIG_TVARV-NAME|TVARVC?-NAME|RVARI_VNAM)[[:space:]]+VALUE[[:space:]]+''([^'']+)'''
        IN lv_upper SUBMATCHES lv_clean lv_sub.
      IF sy-subrc = 0 AND lv_sub IS NOT INITIAL.
        CLEAR ls_ref.
        ls_ref-source_req = is_obj-parent_req.
        ls_ref-source_obj = |{ is_obj-pgmid } { is_obj-object } { iv_unit_label }|.
        ls_ref-param_kind = 'TVARV_CONST'.
        ls_ref-param_name = lv_sub.
        ls_ref-evidence   = lv_ev.
        READ TABLE mt_param_refs WITH KEY source_req = ls_ref-source_req
                                          source_obj = ls_ref-source_obj
                                          param_kind = ls_ref-param_kind
                                          param_name = ls_ref-param_name
                                 TRANSPORTING NO FIELDS.
        IF sy-subrc <> 0.
          APPEND ls_ref TO mt_param_refs.
        ENDIF.
      ENDIF.

      " TVARV / TVARVC / STVARV
      IF lv_upper CS 'TVARVC' OR lv_upper CS 'STVARV' OR
         lv_upper CS 'FROM TVARV' OR lv_upper CS 'TYPE TVARV'.
        CLEAR ls_ref.
        ls_ref-source_req = is_obj-parent_req.
        ls_ref-source_obj = |{ is_obj-pgmid } { is_obj-object } { iv_unit_label }|.
        ls_ref-param_kind = 'TVARVC'.
        ls_ref-param_name = COND #( WHEN lv_upper CS 'TVARVC' THEN 'TVARVC'
                                    WHEN lv_upper CS 'STVARV' THEN 'STVARV'
                                    ELSE 'TVARV' ).
        ls_ref-evidence   = lv_ev.
        READ TABLE mt_param_refs WITH KEY source_req = ls_ref-source_req
                                          source_obj = ls_ref-source_obj
                                          param_kind = ls_ref-param_kind
                                          param_name = ls_ref-param_name
                                 TRANSPORTING NO FIELDS.
        IF sy-subrc <> 0.
          APPEND ls_ref TO mt_param_refs.
        ENDIF.
      ENDIF.

      " GET PARAMETER ID '<ID>' (single ou multiline)
      CLEAR lv_sub.
      FIND FIRST OCCURRENCE OF REGEX 'GET[[:space:]]+PARAMETER[[:space:]]+ID[[:space:]]+''([^'']+)'''
        IN lv_upper SUBMATCHES lv_sub.
      IF sy-subrc = 0 AND lv_sub IS NOT INITIAL.
        CLEAR ls_ref.
        ls_ref-source_req = is_obj-parent_req.
        ls_ref-source_obj = |{ is_obj-pgmid } { is_obj-object } { iv_unit_label }|.
        ls_ref-param_kind = 'PARAMETER_ID'.
        ls_ref-param_name = lv_sub.
        ls_ref-evidence   = lv_ev.
        READ TABLE mt_param_refs WITH KEY source_req = ls_ref-source_req
                                          source_obj = ls_ref-source_obj
                                          param_kind = ls_ref-param_kind
                                          param_name = ls_ref-param_name
                                 TRANSPORTING NO FIELDS.
        IF sy-subrc <> 0.
          APPEND ls_ref TO mt_param_refs.
        ENDIF.
      ENDIF.

      " SELECT ... FROM <tabela Z/Y de parametrizacao ou Txxx> (single ou multiline)
      CLEAR lv_sub.
      FIND FIRST OCCURRENCE OF REGEX
        'FROM[[:space:]]+(([ZY][A-Z0-9_]*(PARAM|PARM|CFG|CONF|CUST|RULE|MAP|CTRL|SETT|CONST)[A-Z0-9_]*)|(T[0-9]{3}[A-Z0-9_]*))'
        IN lv_upper SUBMATCHES lv_sub.
      IF sy-subrc = 0 AND lv_sub IS NOT INITIAL.
        CLEAR ls_ref.
        ls_ref-source_req = is_obj-parent_req.
        ls_ref-source_obj = |{ is_obj-pgmid } { is_obj-object } { iv_unit_label }|.
        ls_ref-param_kind = 'TABELA_PARAM'.
        ls_ref-param_name = lv_sub.
        ls_ref-evidence   = lv_ev.
        READ TABLE mt_param_refs WITH KEY source_req = ls_ref-source_req
                                          source_obj = ls_ref-source_obj
                                          param_kind = ls_ref-param_kind
                                          param_name = ls_ref-param_name
                                 TRANSPORTING NO FIELDS.
        IF sy-subrc <> 0.
          APPEND ls_ref TO mt_param_refs.
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD get_base_quality_text.
    DATA: ls_e070    TYPE e070,
          lv_trfunc  TYPE e070-trfunction,
          lv_trstat  TYPE e070-trstatus,
          lv_parent  TYPE e070-strkorr,
          ls_par     TYPE e070.

    IF iv_no_base = abap_true.
      IF iv_korrnum IS INITIAL.
        rv_text = 'Baixa (nenhuma versao base no VRSD; nao comprova criacao nem ausencia no destino)'.
      ELSE.
        SELECT SINGLE trfunction trstatus strkorr FROM e070
          INTO CORRESPONDING FIELDS OF ls_e070
          WHERE trkorr = iv_korrnum.
        IF sy-subrc = 0 AND ls_e070-trfunction = 'T'.
          rv_text = 'Baixa (unica versao VRSD veio de Transporte de Copia - T; confirmar destino)'.
        ELSE.
          rv_text = 'Baixa (unica versao no VRSD; nao comprova criacao nem ausencia no destino)'.
        ENDIF.
      ENDIF.
      RETURN.
    ENDIF.

    IF iv_korrnum IS INITIAL.
      rv_text = 'Media (versao VRSD local sem request associada; pode diferir do destino)'.
      RETURN.
    ENDIF.

    SELECT SINGLE trfunction trstatus strkorr FROM e070
      INTO CORRESPONDING FIELDS OF ls_e070
      WHERE trkorr = iv_korrnum.
    IF sy-subrc <> 0.
      rv_text = COND #( WHEN iv_fallback = abap_true
                        THEN 'Media (VRSD local com fallback ativo; request base ausente em E070)'
                        ELSE 'Media (VRSD local; request base ausente em E070; pode diferir do destino)' ).
      RETURN.
    ENDIF.

    lv_trfunc = ls_e070-trfunction.
    lv_trstat = ls_e070-trstatus.
    lv_parent = ls_e070-strkorr.
    IF lv_parent IS NOT INITIAL.
      SELECT SINGLE trfunction trstatus FROM e070
        INTO CORRESPONDING FIELDS OF ls_par
        WHERE trkorr = lv_parent.
      IF sy-subrc = 0.
        IF lv_trfunc <> 'T' AND ls_par-trfunction = 'T'.
          lv_trfunc = 'T'.
        ENDIF.
        IF ls_par-trstatus = 'D' OR ls_par-trstatus = 'L'.
          lv_trstat = ls_par-trstatus.
        ENDIF.
      ENDIF.
    ENDIF.

    IF lv_trfunc = 'T'.
      rv_text = 'Ressalva (base VRSD originada em Transporte de Copia - T; confirmar estado no destino)'.
    ELSEIF lv_trstat = 'D' OR lv_trstat = 'L'.
      rv_text = 'Ressalva (base VRSD em request/task modificavel - D/L; pode sofrer alteracoes posteriores)'.
    ELSEIF iv_fallback = abap_true.
      rv_text = 'Ressalva (VRSD local comparado com codigo ativo atual - fallback; pode incluir outras mudancas)'.
    ELSE.
      rv_text = 'Padrao origem (VRSD local de request liberada; NAO garante igualdade com QA/PRD)'.
    ENDIF.
  ENDMETHOD.

  METHOD register_coverage_status.
    IF is_diff-truncated = abap_true.
      ms_cov-truncated = ms_cov-truncated + 1.
    ENDIF.

    CASE is_diff-status_label.
      WHEN 'Comparado' OR 'Comparado (com ressalvas)'.
        ms_cov-compared = ms_cov-compared + 1.
      WHEN 'Sem diferencas'.
        ms_cov-no_diff = ms_cov-no_diff + 1.
      WHEN 'Novo objeto (comprovado)'.
        ms_cov-new_proven = ms_cov-new_proven + 1.
      WHEN 'Sem base anterior (contexto ativo)'.
        ms_cov-no_base_context = ms_cov-no_base_context + 1.
      WHEN 'Excluido'.
        ms_cov-deleted = ms_cov-deleted + 1.
      WHEN 'Inativo / Ausente'.
        ms_cov-inactive_missing = ms_cov-inactive_missing + 1.
      WHEN 'Falha de leitura / Sem autorizacao'.
        ms_cov-read_or_auth_err = ms_cov-read_or_auth_err + 1.
      WHEN 'DDIC enriquecido (metadados ativos)'.
        ms_cov-ddic_enriched = ms_cov-ddic_enriched + 1.
      WHEN 'Nao suportado para diff no MVP'.
        ms_cov-inventory_only = ms_cov-inventory_only + 1.
      WHEN OTHERS.
        ms_cov-inconclusive = ms_cov-inconclusive + 1.
    ENDCASE.
  ENDMETHOD.

  METHOD scan_secrets_in_markdown.
    DATA: lv_line      TYPE string,
          lv_scan_line TYPE string,
          lv_idx       TYPE i,
          ls_alert     TYPE ty_sec_alert.

    CLEAR mt_sec_alerts.

    " ABAP 7.50 REGEX usa sintaxe POSIX (sem \b, sem (?i)): usar IGNORING CASE
    LOOP AT mt_md INTO lv_line.
      lv_idx = sy-tabix.

      FIND FIRST OCCURRENCE OF REGEX
        '(password|passwd|pwd|secret|api_key|apikey|token|bearer)[[:space:]]*[:=][[:space:]]*[''"].{4,}[''"]'
        IN lv_line IGNORING CASE.
      IF sy-subrc = 0.
        CLEAR ls_alert.
        ls_alert-line_no    = lv_idx.
        ls_alert-alert_type = 'possivel_credencial'.
        APPEND ls_alert TO mt_sec_alerts.
      ENDIF.

      FIND FIRST OCCURRENCE OF REGEX
        '-----BEGIN [A-Z ]*PRIVATE KEY-----'
        IN lv_line.
      IF sy-subrc = 0.
        CLEAR ls_alert.
        ls_alert-line_no    = lv_idx.
        ls_alert-alert_type = 'chave_privada'.
        APPEND ls_alert TO mt_sec_alerts.
      ENDIF.

      " Remove tokens de icones SAP (@08@, @S_OK@, @01\QTooltip@) antes de detectar email
      lv_scan_line = lv_line.
      REPLACE ALL OCCURRENCES OF REGEX '@[0-9A-Za-z_]{2,5}(\\Q[^@]*)?@'
        IN lv_scan_line WITH ' '.

      FIND FIRST OCCURRENCE OF REGEX
        '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
        IN lv_scan_line.
      IF sy-subrc = 0.
        CLEAR ls_alert.
        ls_alert-line_no    = lv_idx.
        ls_alert-alert_type = 'email'.
        APPEND ls_alert TO mt_sec_alerts.
      ENDIF.

      FIND FIRST OCCURRENCE OF REGEX
        '[0-9]{3}\.[0-9]{3}\.[0-9]{3}-[0-9]{2}'
        IN lv_line.
      IF sy-subrc = 0.
        CLEAR ls_alert.
        ls_alert-line_no    = lv_idx.
        ls_alert-alert_type = 'cpf_formatado'.
        APPEND ls_alert TO mt_sec_alerts.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD build_markdown.
    DATA: ls_req        TYPE ty_req_info,
          ls_task       TYPE ty_task_info,
          ls_obj        TYPE ty_obj_item,
          ls_corr       TYPE ty_corr_item,
          ls_e071k_s    TYPE ty_e071k_summary,
          ls_toc        TYPE ty_ext_toc_group,
          ls_pref       TYPE ty_param_ref,
          lt_diffs      TYPE STANDARD TABLE OF ty_diff_res,
          ls_diff       TYPE ty_diff_res,
          ls_hist       TYPE ty_vrs_hist,
          lv_line       TYPE string,
          lv_target     TYPE string,
          lv_tar_origin TYPE string,
          lv_date_str   TYPE string,
          lv_time_str   TYPE string,
          lt_shared     TYPE STANDARD TABLE OF ty_obj_item,
          ls_ext        TYPE ty_ext_occ,
          ls_dep        TYPE ty_dep_ref,
          lv_cnt        TYPE i,
          lv_reqs_str   TYPE string,
          lv_comp_key   TYPE string,
          lt_body       TYPE ty_str_tab,
          lt_header     TYPE ty_str_tab,
          lv_pseudo_lbl TYPE string,
          lv_sec_lbl    TYPE string.

    CLEAR: mt_md, mt_seen_comps.

    lv_date_str = |{ sy-datum DATE = ISO }|.
    lv_time_str = |{ sy-uzeit TIME = ISO }|.

    get_target_info( IMPORTING ev_target = lv_target ev_origin = lv_tar_origin ).

    LOOP AT mt_requests INTO ls_req.
      IF lv_reqs_str IS INITIAL.
        lv_reqs_str = ls_req-trkorr.
      ELSE.
        CONCATENATE lv_reqs_str ', ' ls_req-trkorr INTO lv_reqs_str.
      ENDIF.
    ENDLOOP.

    " Monta corpo primeiro para calcular o Resumo de Cobertura exato no cabecalho
    CLEAR mt_md.
    append_md( '## Requests e Inventario' ).
    append_md( '' ).

    LOOP AT mt_requests INTO ls_req.
      append_md( |### Request { ls_req-trkorr }| ).
      append_md( '' ).
      append_md( |- **Descricao**: { escape_md( ls_req-as4text ) }| ).
      append_md( |- **Tipo**: { get_func_text( ls_req-trfunction ) }| ).
      append_md( |- **Status**: { get_status_text( ls_req-trstatus ) }| ).
      append_md( |- **Responsavel**: { pseudo_user( ls_req-as4user ) }| ).
      append_md( |- **Destino configurado**: { ls_req-tarsystem }| ).
      append_md( |- **Data/Hora E070**: { ls_req-as4date DATE = ISO } { ls_req-as4time TIME = ISO }| ).
      append_md( '' ).

      append_md( '#### Tasks' ).
      append_md( '' ).
      lv_cnt = 0.
      LOOP AT mt_tasks INTO ls_task WHERE parent_req = ls_req-trkorr.
        lv_cnt = lv_cnt + 1.
        append_md( |- `{ ls_task-trkorr }` ({ get_func_text( ls_task-trfunction ) } / { get_status_text( ls_task-trstatus ) }) - { pseudo_user( ls_task-as4user ) }: { escape_md( ls_task-as4text ) }| ).
      ENDLOOP.
      IF lv_cnt = 0.
        append_md( '- Nenhuma task vinculada.' ).
      ENDIF.
      append_md( '' ).

      append_md( '#### Inventario de Objetos' ).
      append_md( '' ).
      append_md( '| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |' ).
      append_md( '|---|---|---|---|---|---|' ).
      LOOP AT mt_objects INTO ls_obj WHERE parent_req = ls_req-trkorr.
        IF ls_obj-diff_supp = abap_true.
          lv_line = 'Sim'.
          ms_cov-diff_supported = ms_cov-diff_supported + 1.
        ELSEIF ls_obj-ddic_supp = abap_true AND p_ddic = abap_true.
          lv_line = 'DDIC (metadados)'.
        ELSE.
          lv_line = 'Nao (somente inventario)'.
        ENDIF.
        append_md( |\| { ls_obj-tasks } \| { ls_obj-pgmid } \| { ls_obj-object } \| { ls_obj-obj_name } \| { ls_obj-devclass } \| { lv_line } \|| ).
      ENDLOOP.
      append_md( '' ).

      " Secao separada para registros de controle/liberacao (CORR)
      lv_cnt = 0.
      LOOP AT mt_corr_entries INTO ls_corr WHERE parent_req = ls_req-trkorr.
        IF lv_cnt = 0.
          append_md( '#### Registros de Controle / Liberacao (CORR)' ).
          append_md( '' ).
          append_md( '| Task/Req | PGMID | OBJECT | OBJ_NAME | OBJFUNC |' ).
          append_md( '|---|---|---|---|---|' ).
        ENDIF.
        lv_cnt = lv_cnt + 1.
        append_md( |\| { ls_corr-trkorr } \| { ls_corr-pgmid } \| { ls_corr-object } \| { ls_corr-obj_name } \| { ls_corr-objfunc } \|| ).
      ENDLOOP.
      IF lv_cnt > 0.
        append_md( '' ).
      ENDIF.

      " Secao segura para resumo de chaves E071K (TABU / VDAT - sem revelar chaves sensiveis)
      lv_cnt = 0.
      LOOP AT mt_e071k_sum INTO ls_e071k_s WHERE parent_req = ls_req-trkorr.
        IF lv_cnt = 0.
          append_md( '#### Resumo Seguro de Chaves (E071K)' ).
          append_md( '' ).
          append_md( '- **Nota de privacidade**: chaves brutas (`TABKEY`) nao sao exportadas. Apenas contagens e fingerprints SHA-256/12 de chaves exatas nao genericas.' ).
          append_md( '' ).
          append_md( '| PGMID | OBJECT | OBJ_NAME | Registros E071K | Genericas (*) | Ausentes | Nao interpretaveis | Fingerprints (SHA-256/12) | Status chaves |' ).
          append_md( '|---|---|---|---|---|---|---|---|---|' ).
        ENDIF.
        lv_cnt = lv_cnt + 1.
        append_md( |\| { ls_e071k_s-pgmid } \| { ls_e071k_s-object } \| { ls_e071k_s-obj_name } \| { ls_e071k_s-total_rows } \| { ls_e071k_s-generic_cnt }| &&
                  | \| { ls_e071k_s-missing_cnt } \| { ls_e071k_s-uninterp_cnt } \| { ls_e071k_s-fingerprints } \| { ls_e071k_s-key_status } \|| ).
      ENDLOOP.
      IF lv_cnt > 0.
        append_md( '' ).
      ENDIF.

      IF mv_level = 'INTERMEDIARIA' OR mv_level = 'COMPLETA'.
        append_md( '#### Objetos e Diffs' ).
        append_md( '' ).
        LOOP AT mt_objects INTO ls_obj WHERE parent_req = ls_req-trkorr.
          extract_object_diffs( EXPORTING is_obj = ls_obj IMPORTING et_diffs = lt_diffs ).
          LOOP AT lt_diffs INTO ls_diff.
            " Deduplica comparacoes incluindo OBJ_NAME e identidade de componente mesmo sem VRSD
            lv_comp_key = |{ ls_obj-parent_req }\|{ ls_obj-pgmid }\|{ ls_obj-object }\|{ ls_obj-obj_name }\|{ ls_diff-unit_type }\|{ ls_diff-unit_name }\|{ ls_diff-semantic_name }\|{ ls_diff-vrs_key_used }\|{ ls_diff-before_ver }\|{ ls_diff-after_ver }|.
            READ TABLE mt_seen_comps WITH KEY table_line = lv_comp_key TRANSPORTING NO FIELDS.
            IF sy-subrc = 0.
              ms_cov-comps_deduped = ms_cov-comps_deduped + 1.
              CONTINUE.
            ENDIF.
            APPEND lv_comp_key TO mt_seen_comps.

            register_coverage_status( ls_diff ).

            append_md( |##### { ls_obj-pgmid } { ls_obj-object } `{ ls_diff-semantic_name }` ({ ls_diff-unit_type }: `{ ls_diff-unit_name }`)| ).
            append_md( '' ).
            IF ls_diff-vrs_key_used IS NOT INITIAL.
              append_md( |- **Chave VRSD**: `{ ls_diff-vrs_key_used }`| ).
            ENDIF.
            append_md( |- **Tasks origem**: `{ ls_obj-tasks }`| ).
            append_md( |- **Status da comparacao**: { ls_diff-status_label }| ).
            append_md( |- **Versao anterior (antes)**: { ls_diff-before_prov }| ).
            append_md( |- **Versao analisada (depois)**: { ls_diff-after_prov }| ).
            IF ls_diff-base_quality IS NOT INITIAL.
              append_md( |- **Qualidade da base**: { ls_diff-base_quality }| ).
            ENDIF.
            IF ls_diff-is_context_only = abap_true.
              append_md( |- **Resumo**: { lines( ls_diff-context_lines ) } linhas exportadas como contexto (sem prefixo +)| ).
            ELSEIF ls_diff-ddic_lines IS INITIAL.
              append_md( |- **Resumo**: +{ ls_diff-lines_added } / -{ ls_diff-lines_removed } linhas| ).
            ENDIF.
            IF ls_diff-limit_note IS NOT INITIAL.
              append_md( |- **Limites / Observacoes**: { ls_diff-limit_note }| ).
            ENDIF.
            append_md( '' ).

            IF ls_diff-vrs_history IS NOT INITIAL.
              append_md( '**Historico VRSD recente:**' ).
              append_md( '' ).
              append_md( '| Versao | Request/Task | Autor | Data | Hora |' ).
              append_md( '|---|---|---|---|---|' ).
              LOOP AT ls_diff-vrs_history INTO ls_hist.
                append_md( |\| { ls_hist-versno } \| { ls_hist-korrnum } \| { pseudo_user( ls_hist-author ) } \| { ls_hist-datum DATE = ISO } \| { ls_hist-zeit TIME = ISO } \|| ).
              ENDLOOP.
              append_md( '' ).
            ENDIF.

            IF ls_diff-ddic_lines IS NOT INITIAL.
              LOOP AT ls_diff-ddic_lines INTO lv_line.
                append_md( lv_line ).
              ENDLOOP.
              append_md( '' ).
            ENDIF.

            IF ls_diff-diff_lines IS NOT INITIAL.
              append_md( '```diff' ).
              LOOP AT ls_diff-diff_lines INTO lv_line.
                append_md( lv_line ).
              ENDLOOP.
              append_md( '```' ).
              append_md( '' ).
            ELSEIF ls_diff-context_lines IS NOT INITIAL.
              append_md( '```abap' ).
              LOOP AT ls_diff-context_lines INTO lv_line.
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
    ELSE.
      IF p_extall = abap_true.
        append_md( |- **Escopo do historico externo**: Completo (sem filtro de dias ou limite por objeto). Total: { ms_cov-ext_total }| &&
                  |, exibidos: { ms_cov-ext_shown }, Transportes de Copia agrupados: { ms_cov-ext_toc_grouped }, modificaveis preservados: { ms_cov-ext_modifiable }.| ).
      ELSE.
        append_md( |- **Escopo do historico externo**: Ultimos { p_extday } dia(s), ate { p_extmax } detalhe(s)/objeto (modificaveis sempre preservados). Total bruto: { ms_cov-ext_total }| &&
                  |, filtrados por data: { ms_cov-ext_filtered_date }, omitidos por limite/objeto: { ms_cov-ext_truncated_obj }, Transportes de Copia agrupados: { ms_cov-ext_toc_grouped }, exibidos: { ms_cov-ext_shown }.| ).
      ENDIF.
      append_md( '' ).
      IF mt_ext_occ IS INITIAL.
        append_md( '- Nenhuma ocorrencia externa detalhada dentro dos criterios selecionados.' ).
      ELSE.
        append_md( '| Objeto | Request Externa | Tipo | Pai | Status Pai | Status | Usuario | Data | Descricao |' ).
        append_md( '|---|---|---|---|---|---|---|---|---|' ).
        LOOP AT mt_ext_occ INTO ls_ext.
          append_md( |\| { ls_ext-pgmid } { ls_ext-object } { ls_ext-obj_name } \| { ls_ext-trkorr } \| { get_func_text( ls_ext-trfunction ) } \| { ls_ext-parent_req } \| | &&
                     |{ get_status_text( ls_ext-parent_status ) } \| { get_status_text( ls_ext-trstatus ) } \| { pseudo_user( ls_ext-as4user ) } \| { ls_ext-as4date DATE = ISO } \| { escape_md( ls_ext-as4text ) } \|| ).
        ENDLOOP.
      ENDIF.
      IF mt_ext_toc_grp IS NOT INITIAL.
        append_md( '' ).
        append_md( '**Transportes de Copia (T) agrupados:**' ).
        append_md( '' ).
        append_md( '| Objeto | Qtde ToC | Request Mais Recente | Data Mais Recente | Usuario |' ).
        append_md( '|---|---|---|---|---|' ).
        LOOP AT mt_ext_toc_grp INTO ls_toc.
          append_md( |\| { ls_toc-pgmid } { ls_toc-object } { ls_toc-obj_name } \| { ls_toc-toc_count } \| { ls_toc-latest_req } \| { ls_toc-latest_date DATE = ISO } \| { pseudo_user( ls_toc-latest_user ) } \|| ).
        ENDLOOP.
      ENDIF.
    ENDIF.
    append_md( '' ).

    append_md( '### Referencias de Dependencia Identificadas na Janela' ).
    append_md( '' ).
    IF mt_deps IS INITIAL.
      append_md( '- Nenhuma referencia cruzada direta detectada automaticamente nos diffs (ausencia de evidencia NAO comprova independencia).' ).
    ELSE.
      append_md( '| Request Origem | Objeto Origem | Objeto Referenciado | Tipo de Evidencia | Request(s) no Lote |' ).
      append_md( '|---|---|---|---|---|' ).
      LOOP AT mt_deps INTO ls_dep.
        append_md( |\| { ls_dep-source_req } \| { ls_dep-source_obj } \| { ls_dep-target_obj } \| { ls_dep-ref_type } \| { ls_dep-target_reqs } \|| ).
      ENDLOOP.
    ENDIF.
    append_md( '' ).

    ms_cov-param_refs = lines( mt_param_refs ).
    IF mt_param_refs IS NOT INITIAL.
      append_md( '### Possiveis Parametrizacoes Referenciadas no Codigo' ).
      append_md( '' ).
      append_md( '| Request | Objeto | Tipo | Parametro / Tabela | Evidencia |' ).
      append_md( '|---|---|---|---|---|' ).
      LOOP AT mt_param_refs INTO ls_pref.
        append_md( |\| { ls_pref-source_req } \| { ls_pref-source_obj } \| { ls_pref-param_kind } \| { ls_pref-param_name } \| { ls_pref-evidence } \|| ).
      ENDLOOP.
      append_md( '' ).
    ENDIF.

    append_md( '### Historico de Importacoes' ).
    append_md( '' ).
    append_md( '- **Fonte local**: indisponivel sem RFC/acesso ao STMS do destino. A tabela abaixo mostra apenas o status de liberacao/cabecalho na origem (`E070`) — **NAO comprova importacao no destino (`STMS`)**:' ).
    append_md( '' ).
    append_md( '| Request | Status E070 | Destino | Data E070 | Hora E070 |' ).
    append_md( '|---|---|---|---|---|' ).
    LOOP AT mt_requests INTO ls_req.
      append_md( |\| { ls_req-trkorr } \| { get_status_text( ls_req-trstatus ) } \| { ls_req-tarsystem } \| { ls_req-as4date DATE = ISO } \| { ls_req-as4time TIME = ISO } \|| ).
    ENDLOOP.
    append_md( '' ).

    append_md( '### Qualidade (ATC / SCI / ABAP Unit)' ).
    append_md( '' ).
    append_md( '- Informacao indisponivel automaticamente no export local (sem RFC adicional). Opcionalmente anexe evidencias locais via `--evidence` nos scripts Python.' ).
    append_md( '' ).

    lt_body = mt_md.

    " Monta cabecalho com versao do schema e resumo de cobertura real
    lv_pseudo_lbl = COND #( WHEN p_pseudo = abap_true THEN 'Sim (usuarios mapeados para USR_NNN)' ELSE 'Nao' ).
    lv_sec_lbl    = COND #( WHEN p_secchk = abap_true THEN 'Habilitada (executada antes do download)' ELSE 'Desabilitada' ).

    APPEND '# Exportacao de Transportes SAP para Revisao' TO lt_header.
    APPEND '' TO lt_header.
    APPEND '## Cabecalho do Lote' TO lt_header.
    APPEND '' TO lt_header.
    APPEND |- **Versao do schema**: { gc_schema_version }| TO lt_header.
    APPEND |- **Data da extracao**: { lv_date_str } { lv_time_str }| TO lt_header.
    APPEND |- **Sistema de origem**: { sy-sysid } (Mandante { sy-mandt })| TO lt_header.
    APPEND |- **Sistema de destino**: { lv_target }| TO lt_header.
    APPEND |- **Origem do destino**: { lv_tar_origin }| TO lt_header.
    APPEND |- **Nivel de exportacao**: { mv_level }| TO lt_header.
    APPEND |- **Limite de linhas por diff**: { p_maxln }| TO lt_header.
    APPEND |- **Pseudonimizacao aplicada**: { lv_pseudo_lbl }| TO lt_header.
    APPEND |- **Deteccao de segredos pre-download**: { lv_sec_lbl }| TO lt_header.
    APPEND |- **Requests selecionadas ({ lines( mt_requests ) })**: { lv_reqs_str }| TO lt_header.
    IF p_seq IS NOT INITIAL.
      APPEND |- **Sequencia prevista informada**: { p_seq }| TO lt_header.
    ENDIF.
    APPEND '' TO lt_header.

    APPEND '### Resumo de Cobertura' TO lt_header.
    APPEND '' TO lt_header.
    APPEND |- **Requests / Tasks**: { ms_cov-requests } / { ms_cov-tasks }| TO lt_header.
    APPEND |- **Linhas E071 lidas / Duplicatas agrupadas**: { ms_cov-raw_e071_rows } / { ms_cov-dedup_removed }| TO lt_header.
    APPEND |- **Objetos de repositorio / Registros CORR**: { ms_cov-repo_objects } / { ms_cov-corr_entries }| TO lt_header.
    APPEND |- **Comparacoes deduplicadas**: { ms_cov-comps_deduped }| TO lt_header.
    APPEND |- **Comparados (com diff) / Sem diferencas**: { ms_cov-compared } / { ms_cov-no_diff }| TO lt_header.
    APPEND |- **Novos comprovados / Sem base (contexto ativo)**: { ms_cov-new_proven } / { ms_cov-no_base_context }| TO lt_header.
    APPEND |- **Excluidos / Inativos ou ausentes / Falhas de leitura**: { ms_cov-deleted } / { ms_cov-inactive_missing } / { ms_cov-read_or_auth_err }| TO lt_header.
    APPEND |- **DDIC enriquecido / Somente inventario / Inconclusivos / Truncados**: { ms_cov-ddic_enriched } / { ms_cov-inventory_only } / { ms_cov-inconclusive } / { ms_cov-truncated }| TO lt_header.
    APPEND |- **Objetos TABU/VDAT com resumo E071K / Possiveis parametrizacoes**: { ms_cov-e071k_objects } / { ms_cov-param_refs }| TO lt_header.
    IF mv_level = 'COMPLETA' AND p_ext = abap_true.
      APPEND |- **Historico externo (total / exibidos / filtrados data / omitidos por objeto / ToC agrupados / modificaveis)**: { ms_cov-ext_total }| &&
                  | / { ms_cov-ext_shown } / { ms_cov-ext_filtered_date } / { ms_cov-ext_truncated_obj } / { ms_cov-ext_toc_grouped } / { ms_cov-ext_modifiable }| TO lt_header.
    ENDIF.
    APPEND '' TO lt_header.

    IF mt_warnings IS NOT INITIAL.
      APPEND '### Avisos e Falhas de Leitura' TO lt_header.
      APPEND '' TO lt_header.
      LOOP AT mt_warnings INTO lv_line.
        APPEND |- { lv_line }| TO lt_header.
      ENDLOOP.
      APPEND '' TO lt_header.
    ENDIF.

    CLEAR mt_md.
    APPEND LINES OF lt_header TO mt_md.
    APPEND LINES OF lt_body TO mt_md.
  ENDMETHOD.

  METHOD download_markdown.
    DATA: lv_filename TYPE string,
          lv_path     TYPE string,
          lv_fullpath TYPE string,
          lv_action   TYPE i,
          lv_answer   TYPE c LENGTH 1,
          lv_question TYPE string.

    IF mt_sec_alerts IS NOT INITIAL.
      lv_question = |Foram detectados { lines( mt_sec_alerts ) } alerta(s) de possivel segredo/dado pessoal no arquivo. Deseja salvar mesmo assim?|.
      CALL FUNCTION 'POPUP_TO_CONFIRM'
        EXPORTING
          titlebar              = 'Alerta de Seguranca antes do Download'
          text_question         = lv_question
          text_button_1         = 'Cancelar'
          text_button_2         = 'Salvar assim mesmo'
          default_button        = '1'
          display_cancel_button = ' '
        IMPORTING
          answer                = lv_answer
        EXCEPTIONS
          OTHERS                = 1.
      IF sy-subrc <> 0 OR lv_answer <> '2'.
        MESSAGE 'Download cancelado pelo usuario apos alerta de seguranca.' TYPE 'I'.
        RETURN.
      ENDIF.
    ENDIF.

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
        filename              = lv_fullpath
        filetype              = 'ASC'
        codepage              = '4110'
        write_field_separator = space
      CHANGING
        data_tab              = mt_md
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

  METHOD is_corr_entry.
    rv_is_corr = abap_false.
    IF iv_pgmid = 'CORR'.
      rv_is_corr = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD is_diff_supported.
    rv_support = abap_false.
    IF ( iv_pgmid = 'R3TR' AND ( iv_object = 'PROG' OR iv_object = 'CLAS' OR iv_object = 'FUGR' ) ) OR
       ( iv_pgmid = 'LIMU' AND ( iv_object = 'REPS' OR iv_object = 'METH' OR iv_object = 'FUNC' OR
                                 iv_object = 'CPUB' OR iv_object = 'CPRI' OR
                                 iv_object = 'CPRO' OR iv_object = 'CLSD' ) ).
      rv_support = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD is_ddic_supported.
    rv_support = abap_false.
    IF ( iv_pgmid = 'R3TR' AND ( iv_object = 'TABL' OR iv_object = 'DTEL' OR iv_object = 'DOMA' ) ) OR
       ( iv_pgmid = 'LIMU' AND ( iv_object = 'TABD' OR iv_object = 'DTED' OR iv_object = 'DOMD' ) ).
      rv_support = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD pseudo_user.
    DATA: lv_raw  TYPE string,
          ls_map  TYPE ty_pseudo_map,
          lv_num  TYPE i.

    lv_raw = iv_user.
    CONDENSE lv_raw.
    IF p_pseudo = abap_false OR lv_raw IS INITIAL.
      rv_out = lv_raw.
      RETURN.
    ENDIF.

    READ TABLE mt_pseudo_users INTO ls_map WITH KEY raw_value = lv_raw.
    IF sy-subrc = 0.
      rv_out = ls_map-pseudo_value.
      RETURN.
    ENDIF.

    lv_num = lines( mt_pseudo_users ) + 1.
    ls_map-raw_value    = lv_raw.
    ls_map-pseudo_value = |USR_{ lv_num WIDTH = 3 PAD = '0' ALIGN = RIGHT }|.
    APPEND ls_map TO mt_pseudo_users.
    rv_out = ls_map-pseudo_value.
  ENDMETHOD.

  METHOD get_target_info.
    DATA: ls_req        TYPE ty_req_info,
          lt_targets    TYPE ty_str_tab,
          lv_tgt        TYPE string,
          lv_tgt_up     TYPE string,
          lv_has_rel    TYPE abap_bool.

    CLEAR: ev_target, ev_origin.

    IF p_tarsy IS NOT INITIAL.
      ev_target = p_tarsy.
      lv_tgt_up = p_tarsy.
      TRANSLATE lv_tgt_up TO UPPER CASE.
      IF lv_tgt_up = '/RELEASED/'.
        ev_origin = 'Parametro P_TARSY (destino indeterminado: /RELEASED/)'.
      ELSE.
        ev_origin = 'Parametro P_TARSY'.
      ENDIF.
      RETURN.
    ENDIF.

    LOOP AT mt_requests INTO ls_req WHERE tarsystem IS NOT INITIAL.
      lv_tgt = ls_req-tarsystem.
      CONDENSE lv_tgt.
      lv_tgt_up = lv_tgt.
      TRANSLATE lv_tgt_up TO UPPER CASE.
      IF lv_tgt_up = '/RELEASED/'.
        lv_has_rel = abap_true.
      ENDIF.
      APPEND lv_tgt TO lt_targets.
    ENDLOOP.

    SORT lt_targets.
    DELETE ADJACENT DUPLICATES FROM lt_targets.

    IF lt_targets IS INITIAL.
      ev_target = 'Nao informado'.
      ev_origin = 'Ausente em P_TARSY e E070-TARSYSTEM'.
    ELSEIF lines( lt_targets ) = 1.
      READ TABLE lt_targets INDEX 1 INTO ev_target.
      IF lv_has_rel = abap_true.
        ev_origin = 'E070-TARSYSTEM (destino indeterminado: /RELEASED/)'.
      ELSE.
        ev_origin = 'E070-TARSYSTEM'.
      ENDIF.
    ELSE.
      LOOP AT lt_targets INTO lv_tgt.
        IF ev_target IS INITIAL.
          ev_target = lv_tgt.
        ELSE.
          CONCATENATE ev_target ', ' lv_tgt INTO ev_target.
        ENDIF.
      ENDLOOP.
      IF lv_has_rel = abap_true.
        ev_origin = 'Destinos divergentes em E070-TARSYSTEM (inclui /RELEASED/ indeterminado)'.
      ELSE.
        ev_origin = 'Destinos divergentes em E070-TARSYSTEM'.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD get_status_text.
    CASE iv_status.
      WHEN 'D'. rv_text = 'D (Modificavel)'.
      WHEN 'L'. rv_text = 'L (Modificavel, protegida)'.
      WHEN 'O'. rv_text = 'O (Liberada, importacao iniciada)'.
      WHEN 'R'. rv_text = 'R (Liberada)'.
      WHEN 'N'. rv_text = 'N (Liberada, nao importavel)'.
      WHEN ''.  rv_text = ''.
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
      WHEN ''.  rv_text = ''.
      WHEN OTHERS. rv_text = iv_func.
    ENDCASE.
  ENDMETHOD.

  METHOD append_md.
    APPEND iv_line TO mt_md.
  ENDMETHOD.

  METHOD append_task_unique.
    DATA: lt_parts TYPE ty_str_tab,
          lv_part  TYPE string,
          lv_new   TYPE string.

    lv_new = iv_task.
    CONDENSE lv_new.
    IF lv_new IS INITIAL.
      RETURN.
    ENDIF.

    IF cv_list IS INITIAL.
      cv_list = lv_new.
      RETURN.
    ENDIF.

    SPLIT cv_list AT ',' INTO TABLE lt_parts.
    LOOP AT lt_parts INTO lv_part.
      CONDENSE lv_part.
      IF lv_part = lv_new.
        RETURN.
      ENDIF.
    ENDLOOP.

    CONCATENATE cv_list ', ' lv_new INTO cv_list.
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

AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_file.
  DATA: lv_f4_filename TYPE string,
        lv_f4_path     TYPE string,
        lv_f4_fullpath TYPE string,
        lv_f4_action   TYPE i.

  lv_f4_filename = |sap-transport-review-{ sy-sysid }-{ sy-datum }-{ sy-uzeit }.md|.
  cl_gui_frontend_services=>file_save_dialog(
    EXPORTING
      window_title      = 'Selecionar pasta e arquivo Markdown para salvar'
      default_extension = 'md'
      default_file_name = lv_f4_filename
      file_filter       = 'Markdown (*.md)|*.md|Todos os arquivos (*.*)|*.*'
    CHANGING
      filename          = lv_f4_filename
      path              = lv_f4_path
      fullpath          = lv_f4_fullpath
      user_action       = lv_f4_action
    EXCEPTIONS
      OTHERS            = 1 ).

  IF sy-subrc = 0
     AND lv_f4_action = cl_gui_frontend_services=>action_ok
     AND lv_f4_fullpath IS NOT INITIAL.
    p_file = lv_f4_fullpath.
  ENDIF.

START-OF-SELECTION.
  DATA(lo_extractor) = NEW lcl_transport_extractor( ).
  lo_extractor->run( ).
