# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.2].define(version: 2026_12_24_010000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "plpgsql"

  create_table "account_invitations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "person_id", null: false
    t.uuid "inviter_id", null: false
    t.string "email", null: false
    t.string "status", null: false
    t.integer "generation", default: 0, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "director_event_id"
    t.index ["inviter_id"], name: "index_account_invitations_on_inviter_id"
    t.index ["person_id"], name: "index_account_invitations_on_person_id", unique: true
  end

  create_table "action_text_rich_texts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.text "body"
    t.string "record_type", null: false
    t.uuid "record_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["record_type", "record_id", "name"], name: "index_action_text_rich_texts_uniqueness", unique: true
  end

  create_table "active_storage_attachments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.uuid "record_id", null: false
    t.uuid "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "apparel_exclusions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.string "item_key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "person_id", "item_key"], name: "idx_on_event_id_person_id_item_key_273c0ef948", unique: true
    t.index ["person_id"], name: "index_apparel_exclusions_on_person_id"
  end

  create_table "arrival_windows", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.string "name", null: false
    t.datetime "opened_at"
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "name"], name: "index_arrival_windows_on_event_id_and_name", unique: true
    t.index ["event_id"], name: "index_arrival_windows_on_event_id"
    t.index ["event_id"], name: "one_open_arrival_window", unique: true, where: "((opened_at IS NOT NULL) AND (closed_at IS NULL))"
  end

  create_table "attendance_checks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_attendance_checks_on_event_id"
    t.index ["event_id"], name: "one_open_check_per_event", unique: true, where: "(closed_at IS NULL)"
    t.index ["user_id"], name: "index_attendance_checks_on_user_id"
  end

  create_table "attendance_entries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "attendance_check_id", null: false
    t.uuid "attendee_id", null: false
    t.uuid "user_id"
    t.string "status", default: "pending", null: false
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["attendance_check_id", "attendee_id"], name: "idx_on_attendance_check_id_attendee_id_3ac957f24d", unique: true
    t.index ["attendance_check_id"], name: "index_attendance_entries_on_attendance_check_id"
    t.index ["attendee_id"], name: "index_attendance_entries_on_attendee_id"
    t.index ["user_id"], name: "index_attendance_entries_on_user_id"
  end

  create_table "attendee_movements", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "attendee_id", null: false
    t.uuid "user_id", null: false
    t.string "action", null: false
    t.string "location", null: false
    t.string "responsible_party"
    t.datetime "return_due_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "arrival_note"
    t.index ["attendee_id"], name: "index_attendee_movements_on_attendee_id"
    t.index ["user_id"], name: "index_attendee_movements_on_user_id"
  end

  create_table "attendees", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.string "name", null: false
    t.string "capid"
    t.string "assignment", null: false
    t.string "organization"
    t.string "home_unit"
    t.string "shirt_size"
    t.boolean "student", null: false
    t.boolean "cadet", null: false
    t.string "status", default: "expected", null: false
    t.string "location"
    t.datetime "last_seen_at"
    t.datetime "return_due_at"
    t.datetime "signed_in_at"
    t.datetime "signed_out_at"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "arrival_window_id"
    t.uuid "arrived_window_id"
    t.boolean "expected_late", default: false, null: false
    t.string "late_note"
    t.uuid "sign_in_approved_by_id"
    t.string "sign_in_approval_reason", limit: 150
    t.index ["arrival_window_id"], name: "index_attendees_on_arrival_window_id"
    t.index ["arrived_window_id"], name: "index_attendees_on_arrived_window_id"
    t.index ["event_id", "capid"], name: "index_attendees_on_event_id_and_capid", unique: true
    t.index ["event_id", "person_id"], name: "index_attendees_on_event_id_and_person_id", unique: true
    t.index ["event_id", "status"], name: "index_attendees_on_event_id_and_status"
    t.index ["event_id"], name: "index_attendees_on_event_id"
    t.index ["person_id"], name: "index_attendees_on_person_id"
    t.index ["sign_in_approved_by_id"], name: "index_attendees_on_sign_in_approved_by_id"
  end

  create_table "bed_exemptions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "person_id"], name: "index_bed_exemptions_on_event_id_and_person_id", unique: true
    t.index ["event_id"], name: "index_bed_exemptions_on_event_id"
    t.index ["person_id"], name: "index_bed_exemptions_on_person_id"
  end

  create_table "capwatch_achievement_step_achievements", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "achv_step_task_id"
    t.bigint "achv_id"
    t.bigint "step_id"
    t.bigint "orig_achv_id"
    t.index ["achv_id"], name: "index_capwatch_achievement_step_achievements_on_achv_id"
    t.index ["achv_step_task_id"], name: "idx_on_achv_step_task_id_1365b1fd63"
    t.index ["orig_achv_id"], name: "index_capwatch_achievement_step_achievements_on_orig_achv_id"
    t.index ["step_id"], name: "index_capwatch_achievement_step_achievements_on_step_id"
  end

  create_table "capwatch_achievement_step_tasks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "achv_step_task_id"
    t.bigint "achv_id"
    t.bigint "step_id"
    t.bigint "task_id"
    t.index ["achv_id"], name: "index_capwatch_achievement_step_tasks_on_achv_id"
    t.index ["achv_step_task_id"], name: "index_capwatch_achievement_step_tasks_on_achv_step_task_id"
    t.index ["step_id"], name: "index_capwatch_achievement_step_tasks_on_step_id"
    t.index ["task_id"], name: "index_capwatch_achievement_step_tasks_on_task_id"
  end

  create_table "capwatch_achievements", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "achv_id"
    t.text "achv"
    t.text "functional_area"
    t.index ["achv_id"], name: "index_capwatch_achievements_on_achv_id"
  end

  create_table "capwatch_aircraft", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "wing"
    t.text "unit"
    t.text "region"
    t.text "tailno"
    t.text "call_sign"
    t.text "yr_manf"
    t.text "ac_code"
    t.text "serial_no"
    t.date "date_acq"
    t.date "date_asg"
    t.text "source"
    t.text "engine"
    t.text "yr_refurb"
    t.decimal "cost"
    t.text "lat"
    t.text "long"
    t.text "air_port_id"
    t.text "ttaf_purch"
    t.text "tt_en_purch"
    t.text "ttaf_cur"
    t.text "tt_en_cur"
    t.text "fixed_asset"
    t.text "insured"
    t.text "status"
    t.string "orgid"
    t.text "stock_class"
    t.index ["air_port_id"], name: "index_capwatch_aircraft_on_air_port_id"
    t.index ["orgid"], name: "index_capwatch_aircraft_on_orgid"
    t.index ["serial_no"], name: "index_capwatch_aircraft_on_serial_no"
    t.index ["tailno"], name: "index_capwatch_aircraft_on_tailno"
  end

  create_table "capwatch_aircraft_groups", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "aircraft_type"
    t.bigint "group_id"
    t.integer "tail_wheel"
    t.integer "high_performance"
    t.integer "complex"
    t.text "record_type"
    t.text "classification"
    t.text "ac_rate_type"
    t.date "date_created"
    t.text "user_id"
    t.bigint "acid"
    t.index ["acid"], name: "index_capwatch_aircraft_groups_on_acid"
    t.index ["aircraft_type"], name: "index_capwatch_aircraft_groups_on_aircraft_type"
    t.index ["group_id"], name: "index_capwatch_aircraft_groups_on_group_id"
  end

  create_table "capwatch_attendance_log_attendees", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "attendance_log_id"
    t.string "capid"
    t.boolean "present"
    t.boolean "excused"
    t.boolean "capf160_161"
    t.boolean "uniform"
    t.index ["attendance_log_id", "capid"], name: "idx_on_attendance_log_id_capid_52cb3169cc"
    t.index ["attendance_log_id"], name: "index_capwatch_attendance_log_attendees_on_attendance_log_id"
    t.index ["capid"], name: "index_capwatch_attendance_log_attendees_on_capid"
  end

  create_table "capwatch_attendance_log_guests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "attendance_log_id"
    t.text "gst_name"
    t.text "gst_phone"
    t.text "gst_email"
    t.text "gst_rank"
    t.text "gst_notes"
    t.index ["attendance_log_id"], name: "index_capwatch_attendance_log_guests_on_attendance_log_id"
  end

  create_table "capwatch_attendance_log_meetings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "attendance_log_id"
    t.string "orgid"
    t.text "member_type"
    t.text "location"
    t.text "topics"
    t.datetime "start_date"
    t.datetime "end_date"
    t.text "notes"
    t.index ["attendance_log_id"], name: "index_capwatch_attendance_log_meetings_on_attendance_log_id"
    t.index ["orgid"], name: "index_capwatch_attendance_log_meetings_on_orgid"
  end

  create_table "capwatch_cadet_achievement_approvals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.bigint "cadet_achv_id"
    t.text "status"
    t.string "apr_capid"
    t.text "dsp_reason"
    t.integer "award_no"
    t.boolean "jrotc_waiver"
    t.text "usr_id"
    t.date "date_mod"
    t.text "first_usr"
    t.date "date_created"
    t.boolean "printed_cert"
    t.index ["apr_capid"], name: "index_capwatch_cadet_achievement_approvals_on_apr_capid"
    t.index ["cadet_achv_id"], name: "index_capwatch_cadet_achievement_approvals_on_cadet_achv_id"
    t.index ["capid", "cadet_achv_id"], name: "idx_on_capid_cadet_achv_id_208bb6e600"
  end

  create_table "capwatch_cadet_achievement_definitions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "cadet_achv_id"
    t.text "achv_name"
    t.integer "cur_awd_no"
    t.text "usr_id"
    t.date "date_mod"
    t.text "first_usr"
    t.date "date_created"
    t.text "rank"
    t.index ["cadet_achv_id"], name: "index_capwatch_cadet_achievement_definitions_on_cadet_achv_id"
  end

  create_table "capwatch_cadet_achievement_reports", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "achv_name"
    t.text "apr_date"
    t.text "phy_fit_test"
    t.text "lead_lab_date_p"
    t.integer "lead_lab_score"
    t.text "ae_date_p"
    t.integer "ae_score"
    t.text "mod_test"
    t.text "moral_date_p"
    t.boolean "active_part"
    t.text "active_part_date"
    t.boolean "cadet_oath"
    t.text "cadet_oath_date"
    t.text "leadership_expectations_date"
    t.text "uniform_date"
    t.text "special_activity_date"
    t.text "next_approval_date"
    t.text "staff_service_date"
    t.text "oral_presentation_date"
    t.text "technical_writing_assignment_date"
    t.text "technical_writing_assignment"
    t.text "drill_date"
    t.integer "drill_score"
    t.text "welcome_course_date"
    t.text "essay_date"
    t.text "speech_date"
    t.text "ae_interactive_date"
    t.text "ae_interactive_module"
    t.text "leadership_interactive_date"
    t.index ["capid", "achv_name"], name: "idx_on_capid_achv_name_185991a034"
  end

  create_table "capwatch_cadet_achievements", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.bigint "cadet_achv_id"
    t.date "phy_fit_test"
    t.date "lead_lab_date_p"
    t.integer "lead_lab_score"
    t.date "ae_date_p"
    t.integer "ae_score"
    t.integer "ae_mod"
    t.integer "ae_test"
    t.date "moral_l_date_p"
    t.boolean "active_part"
    t.boolean "other_req"
    t.boolean "sda_report"
    t.text "usr_id"
    t.date "date_mod"
    t.text "first_usr"
    t.date "date_created"
    t.date "drill_date"
    t.integer "drill_score"
    t.text "lead_curr"
    t.boolean "cadet_oath"
    t.text "ae_book_value"
    t.text "mile_run"
    t.decimal "shuttle_run"
    t.integer "sit_and_reach"
    t.integer "push_ups"
    t.integer "curl_ups"
    t.bigint "hfzid"
    t.date "staff_service_date"
    t.text "technical_writing_assignment"
    t.date "technical_writing_assignment_date"
    t.date "oral_presentation_date"
    t.date "speech_date"
    t.date "leadership_essay_date"
    t.index ["cadet_achv_id"], name: "index_capwatch_cadet_achievements_on_cadet_achv_id"
    t.index ["capid", "cadet_achv_id"], name: "index_capwatch_cadet_achievements_on_capid_and_cadet_achv_id"
    t.index ["hfzid"], name: "index_capwatch_cadet_achievements_on_hfzid"
  end

  create_table "capwatch_cadet_activities", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "record_type"
    t.text "location"
    t.date "completed"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["capid", "record_type", "completed"], name: "idx_on_capid_record_type_completed_66d98e2936"
  end

  create_table "capwatch_cadet_awards", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "award"
    t.integer "award_no"
    t.date "completed"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["capid", "award"], name: "index_capwatch_cadet_awards_on_capid_and_award"
  end

  create_table "capwatch_cadet_duty_positions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "duty"
    t.text "funct_area"
    t.text "lvl"
    t.integer "asst"
    t.text "usr_id"
    t.date "date_mod"
    t.string "orgid"
    t.index ["capid", "duty", "asst", "orgid"], name: "idx_on_capid_duty_asst_orgid_924f649340"
    t.index ["orgid"], name: "index_capwatch_cadet_duty_positions_on_orgid"
  end

  create_table "capwatch_cadet_fitness_tests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "hfzid"
    t.string "capid"
    t.date "date_taken"
    t.string "orgid"
    t.boolean "is_passed"
    t.boolean "weather_waiver"
    t.text "pacer_run"
    t.boolean "pacer_run_waiver"
    t.text "pacer_run_passed"
    t.text "mile_run"
    t.boolean "mile_run_waiver"
    t.text "mile_run_passed"
    t.text "curl_up"
    t.boolean "curl_up_waiver"
    t.text "curl_up_passed"
    t.text "push_up"
    t.boolean "push_up_waiver"
    t.text "push_up_passed"
    t.text "sit_and_reach"
    t.boolean "sit_and_reach_waiver"
    t.text "sit_and_reach_passed"
    t.index ["capid"], name: "index_capwatch_cadet_fitness_tests_on_capid"
    t.index ["hfzid"], name: "index_capwatch_cadet_fitness_tests_on_hfzid"
    t.index ["orgid"], name: "index_capwatch_cadet_fitness_tests_on_orgid"
  end

  create_table "capwatch_cadet_phases", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.integer "record_type"
    t.date "completed"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["capid", "record_type"], name: "index_capwatch_cadet_phases_on_capid_and_record_type"
  end

  create_table "capwatch_cadet_ranks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "rank"
    t.date "rank_date"
    t.text "waiver"
    t.text "usr_id"
    t.date "date_mod"
    t.text "first_usr"
    t.date "date_created"
    t.index ["capid", "rank"], name: "index_capwatch_cadet_ranks_on_capid_and_rank"
  end

  create_table "capwatch_commanders", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "orgid"
    t.text "region"
    t.text "wing"
    t.text "unit"
    t.string "capid"
    t.date "date_asg"
    t.text "usr_id"
    t.date "date_mod"
    t.text "name_last"
    t.text "name_first"
    t.text "name_middle"
    t.text "name_suffix"
    t.text "rank"
    t.index ["capid"], name: "index_capwatch_commanders_on_capid"
    t.index ["orgid"], name: "index_capwatch_commanders_on_orgid"
  end

  create_table "capwatch_download_dates", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "download_date"
  end

  create_table "capwatch_duty_positions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "duty"
    t.text "funct_area"
    t.text "lvl"
    t.integer "asst"
    t.text "usr_id"
    t.date "date_mod"
    t.string "orgid"
    t.index ["capid", "duty", "asst", "orgid"], name: "idx_on_capid_duty_asst_orgid_236800d27f"
    t.index ["orgid"], name: "index_capwatch_duty_positions_on_orgid"
  end

  create_table "capwatch_equipment", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "assetcd"
    t.text "stkcls"
    t.text "noun"
    t.text "make"
    t.text "source_model"
    t.text "descrp"
    t.text "sernum"
    t.text "region"
    t.text "wing"
    t.text "unit"
    t.text "dept"
    t.date "inserv"
    t.decimal "cost"
    t.text "docnum"
    t.text "fstusr"
    t.date "fstdtm"
    t.text "lstusr"
    t.date "lstdtm"
    t.text "remarks"
    t.text "barcode"
    t.text "nsn"
    t.text "demil"
    t.boolean "hazmat"
    t.string "orgid"
    t.date "acqdate"
    t.text "source"
    t.text "location"
    t.text "owner"
    t.text "status"
    t.text "demilinstructions"
    t.integer "pcn"
    t.boolean "encryption"
    t.boolean "tracked_expendable"
    t.boolean "green_flag"
    t.string "issued_capid"
    t.date "issued_date"
    t.date "issue_accept_date"
    t.index ["assetcd"], name: "index_capwatch_equipment_on_assetcd"
    t.index ["barcode"], name: "index_capwatch_equipment_on_barcode"
    t.index ["issued_capid"], name: "index_capwatch_equipment_on_issued_capid"
    t.index ["orgid"], name: "index_capwatch_equipment_on_orgid"
    t.index ["sernum"], name: "index_capwatch_equipment_on_sernum"
  end

  create_table "capwatch_equipment_histories", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "stkcls"
    t.text "noun"
    t.text "make"
    t.text "source_model"
    t.text "descrp"
    t.text "sernum"
    t.text "region"
    t.text "wing"
    t.text "unit"
    t.text "dept"
    t.date "inserv"
    t.decimal "cost"
    t.text "docnum"
    t.text "fstusr"
    t.date "fstdtm"
    t.text "lstusr"
    t.date "lstdtm"
    t.text "trnusr"
    t.date "trndtm"
    t.text "trntyp"
    t.text "rec_id"
    t.text "hist_id"
    t.text "remarks"
    t.text "barcode"
    t.text "nsn"
    t.text "demil"
    t.boolean "hazmat"
    t.string "orgid"
    t.date "acqdate"
    t.text "source"
    t.text "location"
    t.text "owner"
    t.text "status"
    t.text "demilinstructions"
    t.integer "pcn"
    t.boolean "encryption"
    t.boolean "tracked_expendable"
    t.boolean "green_flag"
    t.string "issued_capid"
    t.date "issued_date"
    t.date "issue_accept_date"
    t.index ["barcode"], name: "index_capwatch_equipment_histories_on_barcode"
    t.index ["hist_id"], name: "index_capwatch_equipment_histories_on_hist_id"
    t.index ["issued_capid"], name: "index_capwatch_equipment_histories_on_issued_capid"
    t.index ["orgid"], name: "index_capwatch_equipment_histories_on_orgid"
    t.index ["rec_id"], name: "index_capwatch_equipment_histories_on_rec_id"
    t.index ["sernum"], name: "index_capwatch_equipment_histories_on_sernum"
  end

  create_table "capwatch_flights", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "rec_id"
    t.text "trnx_num"
    t.text "mission_num"
    t.text "mission_type"
    t.date "flt_date"
    t.text "flt_type"
    t.integer "ac_rate_group"
    t.boolean "cap_owned"
    t.text "tail_num"
    t.string "pilot_capid"
    t.date "ferry_date"
    t.decimal "tow_time"
    t.decimal "ferry_time"
    t.decimal "tot_flt_time"
    t.decimal "ferry_amt"
    t.decimal "gas_amt"
    t.text "tow_type"
    t.decimal "tow_amt"
    t.text "created_by"
    t.date "date_created"
    t.text "usr_id"
    t.date "date_mod"
    t.text "comments"
    t.bigint "hist_id"
    t.text "table_id"
    t.text "wing"
    t.index ["hist_id"], name: "index_capwatch_flights_on_hist_id"
    t.index ["mission_num"], name: "index_capwatch_flights_on_mission_num"
    t.index ["pilot_capid"], name: "index_capwatch_flights_on_pilot_capid"
    t.index ["rec_id"], name: "index_capwatch_flights_on_rec_id"
    t.index ["table_id"], name: "index_capwatch_flights_on_table_id"
    t.index ["tail_num"], name: "index_capwatch_flights_on_tail_num"
    t.index ["trnx_num"], name: "index_capwatch_flights_on_trnx_num"
  end

  create_table "capwatch_member_achievements", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.bigint "achv_id"
    t.text "status"
    t.date "originally_accomplished"
    t.date "completed"
    t.date "expiration"
    t.string "auth_by_capid"
    t.text "auth_reason"
    t.date "auth_date"
    t.text "source"
    t.bigint "rec_id"
    t.text "first_usr"
    t.date "date_created"
    t.text "usr_id"
    t.date "date_mod"
    t.string "orgid"
    t.index ["achv_id"], name: "index_capwatch_member_achievements_on_achv_id"
    t.index ["auth_by_capid"], name: "index_capwatch_member_achievements_on_auth_by_capid"
    t.index ["capid", "achv_id", "status"], name: "idx_on_capid_achv_id_status_9586905c40"
    t.index ["orgid"], name: "index_capwatch_member_achievements_on_orgid"
    t.index ["rec_id"], name: "index_capwatch_member_achievements_on_rec_id"
  end

  create_table "capwatch_member_addresses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "record_type"
    t.text "priority"
    t.text "addr1"
    t.text "addr2"
    t.text "city"
    t.text "state"
    t.text "zip"
    t.decimal "latitude"
    t.decimal "longitude"
    t.text "usr_id"
    t.date "date_mod"
    t.bigint "rec_id"
    t.index ["capid", "record_type", "priority"], name: "idx_on_capid_record_type_priority_dd6a980e29"
    t.index ["rec_id"], name: "index_capwatch_member_addresses_on_rec_id"
  end

  create_table "capwatch_member_characteristics", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "hair"
    t.text "eyes"
    t.text "cap_driver_l_no"
    t.integer "height"
    t.integer "weight"
    t.text "user_id"
    t.date "date_mod"
    t.text "emer_notify"
    t.text "emer_notify_phone"
    t.boolean "military_dpd"
    t.text "branch_of_service"
    t.index ["capid"], name: "index_capwatch_member_characteristics_on_capid"
  end

  create_table "capwatch_member_committees", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "committee"
    t.boolean "chair"
    t.string "orgid"
    t.date "date_assigned"
    t.index ["capid"], name: "index_capwatch_member_committees_on_capid"
    t.index ["orgid"], name: "index_capwatch_member_committees_on_orgid"
  end

  create_table "capwatch_member_contacts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "record_type"
    t.text "priority"
    t.text "contact"
    t.text "usr_id"
    t.date "date_mod"
    t.boolean "do_not_contact"
    t.text "contact_name"
    t.index "lower(btrim(contact))", name: "idx_contact_normalized"
    t.index ["capid", "record_type", "priority"], name: "idx_on_capid_record_type_priority_ac822ef5f9"
  end

  create_table "capwatch_member_currencies", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "tolid"
    t.string "capid"
    t.text "record_type"
    t.text "timeof_day"
    t.date "tol_date"
    t.text "cat"
    t.text "classification"
    t.text "usr_id"
    t.date "date_created"
    t.date "date_mod"
    t.index ["capid"], name: "index_capwatch_member_currencies_on_capid"
    t.index ["tolid"], name: "index_capwatch_member_currencies_on_tolid"
  end

  create_table "capwatch_member_instrumentation", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "record_type"
    t.date "date"
    t.bigint "rec_id"
    t.text "first_usr"
    t.date "date_created"
    t.text "usr_id"
    t.date "date_mod"
    t.bigint "hist_id"
    t.index ["capid"], name: "index_capwatch_member_instrumentation_on_capid"
    t.index ["hist_id"], name: "index_capwatch_member_instrumentation_on_hist_id"
    t.index ["rec_id"], name: "index_capwatch_member_instrumentation_on_rec_id"
  end

  create_table "capwatch_member_permissions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.integer "orgid_lvl"
    t.text "mbr_name"
    t.text "region"
    t.text "wing"
    t.text "unit"
    t.text "mbr_unit"
    t.text "scope"
    t.date "expiration"
    t.text "usr_id"
    t.text "web_app_name"
    t.text "funct_area"
    t.text "web_mod_name"
    t.text "process"
    t.date "date_mod"
    t.index ["capid"], name: "index_capwatch_member_permissions_on_capid"
  end

  create_table "capwatch_member_tasks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.bigint "task_id"
    t.bigint "source_id"
    t.text "status"
    t.date "originally_accomplished"
    t.date "completed"
    t.date "expiration"
    t.string "auth_by_capid"
    t.text "auth_reason"
    t.date "auth_date"
    t.text "source"
    t.bigint "rec_id"
    t.text "first_usr"
    t.date "date_created"
    t.text "usr_id"
    t.date "date_mod"
    t.string "eval_capid"
    t.text "mission_id"
    t.text "cert_id"
    t.text "check_pilot"
    t.string "orgid"
    t.text "aircraft_type"
    t.index ["auth_by_capid"], name: "index_capwatch_member_tasks_on_auth_by_capid"
    t.index ["capid", "task_id", "source_id", "status"], name: "idx_on_capid_task_id_source_id_status_73ff6dd08c"
    t.index ["cert_id"], name: "index_capwatch_member_tasks_on_cert_id"
    t.index ["eval_capid"], name: "index_capwatch_member_tasks_on_eval_capid"
    t.index ["mission_id"], name: "index_capwatch_member_tasks_on_mission_id"
    t.index ["orgid"], name: "index_capwatch_member_tasks_on_orgid"
    t.index ["rec_id"], name: "index_capwatch_member_tasks_on_rec_id"
    t.index ["source_id"], name: "index_capwatch_member_tasks_on_source_id"
    t.index ["task_id"], name: "index_capwatch_member_tasks_on_task_id"
  end

  create_table "capwatch_member_transfers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.date "transfer_date"
    t.string "to_orgid"
    t.string "to_approval_capid"
    t.text "to_approval_name"
    t.date "to_approval_date"
    t.string "from_orgid"
    t.string "from_approval_capid"
    t.text "from_approval_name"
    t.date "from_approval_date"
    t.text "comments"
    t.text "status"
    t.text "user_id"
    t.date "date_mod"
    t.date "date_created"
    t.index ["capid", "transfer_date"], name: "index_capwatch_member_transfers_on_capid_and_transfer_date"
    t.index ["from_approval_capid"], name: "index_capwatch_member_transfers_on_from_approval_capid"
    t.index ["from_orgid"], name: "index_capwatch_member_transfers_on_from_orgid"
    t.index ["to_approval_capid"], name: "index_capwatch_member_transfers_on_to_approval_capid"
    t.index ["to_orgid"], name: "index_capwatch_member_transfers_on_to_orgid"
  end

  create_table "capwatch_members", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid", null: false
    t.text "ssn"
    t.text "name_last"
    t.text "name_first"
    t.text "name_middle"
    t.text "name_suffix"
    t.text "gender"
    t.date "dob"
    t.text "profession"
    t.text "education_level"
    t.text "citizen"
    t.string "orgid"
    t.text "wing"
    t.text "unit"
    t.text "rank"
    t.date "joined"
    t.date "expiration"
    t.date "org_joined"
    t.text "usr_id"
    t.date "date_mod"
    t.text "ls_code"
    t.text "record_type"
    t.date "rank_date"
    t.text "region"
    t.text "mbr_status"
    t.text "pic_status"
    t.date "pic_date"
    t.text "cdt_waiver"
    t.text "ethnicity"
    t.index ["capid"], name: "index_capwatch_members_on_capid", unique: true
    t.index ["orgid"], name: "index_capwatch_members_on_orgid"
    t.index ["wing", "unit"], name: "index_capwatch_members_on_wing_and_unit"
  end

  create_table "capwatch_monthly_safety_briefings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.bigint "briefing_id"
    t.text "other_briefings"
    t.date "date_completed"
    t.date "expiration_date"
    t.text "first_usr"
    t.date "date_created"
    t.text "usr_id"
    t.date "date_mod"
    t.text "title"
    t.string "orgid"
    t.index ["briefing_id"], name: "index_capwatch_monthly_safety_briefings_on_briefing_id"
    t.index ["capid", "briefing_id", "date_completed"], name: "idx_on_capid_briefing_id_date_completed_24db02fd51"
    t.index ["orgid"], name: "index_capwatch_monthly_safety_briefings_on_orgid"
  end

  create_table "capwatch_organization_addresses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "orgid"
    t.text "wing"
    t.text "unit"
    t.text "record_type"
    t.text "priority"
    t.text "addr1"
    t.text "addr2"
    t.text "city"
    t.text "state"
    t.text "zip"
    t.text "latitude"
    t.text "longitude"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["orgid", "record_type", "priority"], name: "idx_on_orgid_record_type_priority_1b36ae2f58"
  end

  create_table "capwatch_organization_contacts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "orgid"
    t.text "wing"
    t.text "unit"
    t.text "record_type"
    t.text "priority"
    t.text "contact"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["orgid", "record_type", "priority"], name: "idx_on_orgid_record_type_priority_22b9d22c6d"
  end

  create_table "capwatch_organization_meetings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "orgid"
    t.text "wing"
    t.text "unit"
    t.text "meet_time"
    t.text "meet_day"
    t.date "activity_date"
    t.text "descr"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["orgid"], name: "index_capwatch_organization_meetings_on_orgid"
  end

  create_table "capwatch_organization_squadron_of_merits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "orgid"
    t.integer "start_str"
    t.integer "end_str"
    t.integer "new_cdt"
    t.integer "total_renewed"
    t.integer "mitch_cnt"
    t.integer "earh_cnt"
    t.integer "eaker_cnt"
    t.integer "spaatz_cnt"
    t.integer "wright_bros_cnt"
    t.integer "frst_enc_cnt"
    t.text "o_flights"
    t.decimal "flight99"
    t.date "cnt_date"
    t.index ["orgid"], name: "index_capwatch_organization_squadron_of_merits_on_orgid"
  end

  create_table "capwatch_organization_statistics", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "orgid"
    t.text "region"
    t.text "wing"
    t.text "unit"
    t.text "mbr_type"
    t.text "cnt_type"
    t.integer "quantity"
    t.date "cnt_date"
    t.index ["orgid", "cnt_date"], name: "index_capwatch_organization_statistics_on_orgid_and_cnt_date"
  end

  create_table "capwatch_organizations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "orgid", null: false
    t.text "region"
    t.text "wing"
    t.text "unit"
    t.integer "next_level"
    t.text "name"
    t.text "record_type"
    t.date "date_chartered"
    t.text "status"
    t.text "scope"
    t.text "usr_id"
    t.date "date_mod"
    t.text "first_usr"
    t.date "date_created"
    t.date "date_received"
    t.text "org_notes"
    t.index ["next_level"], name: "index_capwatch_organizations_on_next_level"
    t.index ["orgid"], name: "index_capwatch_organizations_on_orgid", unique: true
  end

  create_table "capwatch_orientation_flights", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "wing"
    t.text "unit"
    t.decimal "amount"
    t.integer "syllabus"
    t.integer "record_type"
    t.date "flt_date"
    t.date "trans_date"
    t.text "flt_rls_num"
    t.text "acft_tail_num"
    t.decimal "flt_time"
    t.text "lst_usr"
    t.date "lst_date_mod"
    t.text "comments"
    t.index ["capid"], name: "index_capwatch_orientation_flights_on_capid"
    t.index ["flt_rls_num"], name: "index_capwatch_orientation_flights_on_flt_rls_num"
  end

  create_table "capwatch_pl_groups", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "group_id"
    t.bigint "path_id"
    t.text "group_name"
    t.integer "number_of_required_tasks"
    t.boolean "awards_extra_credit"
    t.index ["group_id"], name: "index_capwatch_pl_groups_on_group_id"
    t.index ["path_id"], name: "index_capwatch_pl_groups_on_path_id"
  end

  create_table "capwatch_pl_instructors", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "full_name"
    t.string "capid"
    t.text "region"
    t.text "wing"
    t.text "unit"
    t.text "instructor_type"
    t.text "category"
    t.text "path_name"
    t.index ["capid"], name: "index_capwatch_pl_instructors_on_capid"
  end

  create_table "capwatch_pl_lookups", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "lookup_id"
    t.text "lookup_type"
    t.text "lookup_value"
    t.index ["lookup_id"], name: "index_capwatch_pl_lookups_on_lookup_id"
  end

  create_table "capwatch_pl_member_path_credits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "member_path_credit_id"
    t.bigint "path_id"
    t.string "capid"
    t.bigint "status_id"
    t.date "completed"
    t.date "expiration"
    t.text "extra_credit_earned"
    t.index ["capid"], name: "index_capwatch_pl_member_path_credits_on_capid"
    t.index ["member_path_credit_id"], name: "index_capwatch_pl_member_path_credits_on_member_path_credit_id"
    t.index ["path_id"], name: "index_capwatch_pl_member_path_credits_on_path_id"
    t.index ["status_id"], name: "index_capwatch_pl_member_path_credits_on_status_id"
  end

  create_table "capwatch_pl_member_task_credits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "member_task_credit_id"
    t.bigint "task_id"
    t.string "capid"
    t.bigint "status_id"
    t.date "completed"
    t.date "expiration"
    t.text "comments"
    t.text "additional_options"
    t.index ["capid"], name: "index_capwatch_pl_member_task_credits_on_capid"
    t.index ["member_task_credit_id"], name: "index_capwatch_pl_member_task_credits_on_member_task_credit_id"
    t.index ["status_id"], name: "index_capwatch_pl_member_task_credits_on_status_id"
    t.index ["task_id"], name: "index_capwatch_pl_member_task_credits_on_task_id"
  end

  create_table "capwatch_pl_paths", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "path_id"
    t.text "path_name"
    t.index ["path_id"], name: "index_capwatch_pl_paths_on_path_id"
  end

  create_table "capwatch_pl_task_group_assignments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "task_group_assignment_id"
    t.bigint "task_id"
    t.bigint "group_id"
    t.index ["group_id"], name: "index_capwatch_pl_task_group_assignments_on_group_id"
    t.index ["task_group_assignment_id"], name: "idx_on_task_group_assignment_id_e0e7891f11"
    t.index ["task_id"], name: "index_capwatch_pl_task_group_assignments_on_task_id"
  end

  create_table "capwatch_pl_tasks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "task_id"
    t.text "task_name"
    t.text "description"
    t.index ["task_id"], name: "index_capwatch_pl_tasks_on_task_id"
  end

  create_table "capwatch_properties", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "wing"
    t.text "unit"
    t.text "prop_code"
    t.text "addr1"
    t.text "addr2"
    t.text "city"
    t.text "state"
    t.text "zip"
    t.text "prop_type"
    t.decimal "value"
    t.decimal "rent"
    t.text "instrument"
    t.text "owner"
    t.date "acq_date"
    t.date "expir_date"
    t.text "remarks"
    t.string "orgid"
    t.index ["orgid"], name: "index_capwatch_properties_on_orgid"
    t.index ["prop_code"], name: "index_capwatch_properties_on_prop_code"
  end

  create_table "capwatch_quarterly_safety_briefings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.date "date_completed"
    t.date "expiration_date"
    t.text "first_usr"
    t.date "date_created"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["capid", "date_completed"], name: "idx_on_capid_date_completed_01ac2f3904"
  end

  create_table "capwatch_safety_briefings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "source_id"
    t.text "briefing_type"
    t.index ["source_id"], name: "index_capwatch_safety_briefings_on_source_id"
  end

  create_table "capwatch_senior_awards", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "award"
    t.integer "award_no"
    t.date "completed"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["capid", "award"], name: "index_capwatch_senior_awards_on_capid_and_award"
  end

  create_table "capwatch_senior_levels", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "lvl"
    t.date "completed"
    t.text "usr_id"
    t.date "date_mod"
    t.text "first_usr"
    t.date "date_created"
    t.bigint "rec_id"
    t.index ["capid", "lvl"], name: "index_capwatch_senior_levels_on_capid_and_lvl"
    t.index ["rec_id"], name: "index_capwatch_senior_levels_on_rec_id"
  end

  create_table "capwatch_snapshots", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.binary "archive", null: false
    t.jsonb "counts", default: {}, null: false
    t.datetime "downloaded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "capwatch_specialty_tracks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "track"
    t.text "track_level"
    t.text "how_complete"
    t.date "completed"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["capid", "track", "track_level"], name: "idx_on_capid_track_track_level_beafe59a46"
  end

  create_table "capwatch_tasks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "task_id"
    t.text "task_name"
    t.text "functional_area"
    t.index ["task_id"], name: "index_capwatch_tasks_on_task_id"
  end

  create_table "capwatch_training", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.text "type_crs"
    t.text "how_complete"
    t.text "crs_id"
    t.date "completed"
    t.text "usr_id"
    t.date "date_mod"
    t.index ["capid", "type_crs", "completed"], name: "index_capwatch_training_on_capid_and_type_crs_and_completed"
    t.index ["crs_id"], name: "index_capwatch_training_on_crs_id"
  end

  create_table "capwatch_vehicle_maintenance", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "vehicle_cap_id"
    t.text "performed_by"
    t.date "date_of_maint"
    t.text "parts_list"
    t.decimal "man_hours"
    t.decimal "cost"
    t.text "remarks"
    t.index ["vehicle_cap_id", "date_of_maint"], name: "idx_on_vehicle_cap_id_date_of_maint_0098dfc15d"
  end

  create_table "capwatch_vehicle_usage", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "vehicle_cap_id"
    t.date "usage_date"
    t.integer "admin_times_used"
    t.decimal "admin_hours_used"
    t.integer "cadet_activities_times_used"
    t.decimal "cadet_activities_hours_used"
    t.integer "mission_support_times_used"
    t.decimal "mission_support_hours_used"
    t.integer "other_times_used"
    t.decimal "other_hours_used"
    t.text "description"
    t.integer "total_times_used"
    t.decimal "total_hours_used"
    t.integer "odometer"
    t.integer "total_miles"
    t.index ["vehicle_cap_id", "usage_date"], name: "index_capwatch_vehicle_usage_on_vehicle_cap_id_and_usage_date"
  end

  create_table "capwatch_vehicles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.text "wing"
    t.text "unit"
    t.text "region"
    t.string "vehicle_cap_id"
    t.text "dept"
    t.text "make"
    t.text "yr_mfgr"
    t.text "veh_type"
    t.integer "roadable"
    t.text "vin_id"
    t.date "acq_date"
    t.text "source"
    t.text "source_type"
    t.decimal "curr_value"
    t.text "ins_prem"
    t.text "odometer"
    t.text "fixed_asset"
    t.string "orgid"
    t.index ["orgid"], name: "index_capwatch_vehicles_on_orgid"
    t.index ["vehicle_cap_id"], name: "index_capwatch_vehicles_on_vehicle_cap_id"
    t.index ["vin_id"], name: "index_capwatch_vehicles_on_vin_id"
  end

  create_table "dorm_beds", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "dorm_room_id", null: false
    t.uuid "event_id", null: false
    t.uuid "person_id"
    t.integer "number", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["dorm_room_id", "number"], name: "index_dorm_beds_on_dorm_room_id_and_number", unique: true
    t.index ["dorm_room_id"], name: "index_dorm_beds_on_dorm_room_id"
    t.index ["event_id", "person_id"], name: "index_dorm_beds_on_event_id_and_person_id", unique: true
    t.index ["event_id"], name: "index_dorm_beds_on_event_id"
    t.index ["person_id"], name: "index_dorm_beds_on_person_id"
  end

  create_table "dorm_buildings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "event_id, lower((name)::text)", name: "index_dorm_buildings_on_event_id_lower_name", unique: true
    t.index ["event_id"], name: "index_dorm_buildings_on_event_id"
  end

  create_table "dorm_rooms", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "dorm_building_id", null: false
    t.string "name", null: false
    t.string "suite"
    t.string "status", default: "available", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "privileged", default: false, null: false
    t.index "dorm_building_id, lower((name)::text)", name: "index_dorm_rooms_on_dorm_building_id_lower_name", unique: true
    t.index ["dorm_building_id"], name: "index_dorm_rooms_on_dorm_building_id"
  end

  create_table "equipment_issues", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "returned_by_id"
    t.string "item", null: false
    t.integer "quantity", default: 1, null: false
    t.boolean "returnable", default: true, null: false
    t.datetime "returned_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.index ["event_id"], name: "index_equipment_issues_on_event_id"
    t.index ["person_id"], name: "index_equipment_issues_on_person_id"
    t.index ["returned_by_id"], name: "index_equipment_issues_on_returned_by_id"
    t.index ["user_id"], name: "index_equipment_issues_on_user_id"
    t.check_constraint "quantity > 0", name: "positive_equipment_quantity"
  end

  create_table "event_departments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "event_id, lower((name)::text)", name: "index_event_departments_on_event_id_lower_name", unique: true
    t.index ["event_id"], name: "index_event_departments_on_event_id"
  end

  create_table "event_organizations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "parent_id"
    t.string "name", null: false
    t.boolean "student_assignable", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_event_organizations_on_event_id"
    t.index ["parent_id"], name: "index_event_organizations_on_parent_id"
    t.check_constraint "parent_id <> id", name: "event_organizations_not_self"
  end

  create_table "event_permission_grants", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "event_permission_set_id"
    t.string "capability"
    t.string "recipient", null: false
    t.string "coverage", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "recipient"], name: "index_event_permission_grants_on_event_id_and_recipient"
    t.index ["event_id"], name: "index_event_permission_grants_on_event_id"
    t.index ["event_permission_set_id"], name: "index_event_permission_grants_on_event_permission_set_id"
  end

  create_table "event_permission_group_memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_permission_group_id", null: false
    t.uuid "person_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_permission_group_id", "person_id"], name: "idx_on_event_permission_group_id_person_id_f8567bfb62", unique: true
    t.index ["person_id"], name: "index_event_permission_group_memberships_on_person_id"
  end

  create_table "event_permission_groups", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.string "name", limit: 100, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "event_id, lower((name)::text)", name: "index_event_permission_groups_on_event_id_lower_name", unique: true
    t.index ["event_id"], name: "index_event_permission_groups_on_event_id"
  end

  create_table "event_permission_set_entries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_permission_set_id", null: false
    t.string "capability", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_permission_set_id", "capability"], name: "idx_on_event_permission_set_id_capability_6e6cfc72d5", unique: true
    t.index ["event_permission_set_id"], name: "index_event_permission_set_entries_on_event_permission_set_id"
  end

  create_table "event_permission_sets", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "event_id, lower((name)::text)", name: "index_event_permission_sets_on_event_id_lower_name", unique: true
    t.index ["event_id"], name: "index_event_permission_sets_on_event_id"
  end

  create_table "events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "orgid", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.date "start_date"
    t.date "end_date"
    t.text "registration_zone_url"
    t.uuid "activity_director_id"
    t.string "registration_zone_experience_id"
    t.datetime "roster_frozen_at"
    t.datetime "processing_started_at"
    t.string "checklist_barcode_type", default: "code128", null: false
    t.string "luggage_barcode_type", default: "datamatrix", null: false
    t.string "accountability_phase", default: "preparation", null: false
    t.datetime "shirt_sizes_locked_at"
    t.string "slug", null: false
    t.string "custom_slug"
    t.jsonb "apparel_plan", default: {}, null: false
    t.string "meal_names", default: ["Breakfast", "Lunch", "Dinner"], null: false, array: true
    t.string "meal_locations", default: [], null: false, array: true
    t.string "meal_time_zone", default: "Central Time (US & Canada)", null: false
    t.uuid "training_edition_id"
    t.datetime "training_published_at"
    t.string "training_mode", default: "organization", null: false
    t.string "published_training_mode", default: "organization", null: false
    t.string "metar_station", limit: 4
    t.decimal "weather_latitude", precision: 9, scale: 6
    t.decimal "weather_longitude", precision: 9, scale: 6
    t.integer "forecast_days_before", default: 1, null: false
    t.integer "forecast_days_after", default: 1, null: false
    t.string "checklist_matrix_version", default: "14x14", null: false
    t.string "checklist_qr_level", default: "H", null: false
    t.integer "checklist_square_mm", default: 13, null: false
    t.integer "checklist_bar_width_mm", default: 44, null: false
    t.integer "checklist_bar_height_mm", default: 9, null: false
    t.string "luggage_matrix_version", default: "16x16", null: false
    t.string "luggage_qr_level", default: "H", null: false
    t.integer "luggage_square_mm", default: 18, null: false
    t.integer "luggage_bar_width_mm", default: 44, null: false
    t.integer "luggage_bar_height_mm", default: 12, null: false
    t.index ["activity_director_id"], name: "index_events_on_activity_director_id"
    t.index ["orgid"], name: "index_events_on_orgid"
    t.index ["slug"], name: "index_events_on_slug", unique: true
    t.index ["training_edition_id"], name: "index_events_on_training_edition_id"
    t.check_constraint "start_date IS NULL AND end_date IS NULL OR start_date IS NOT NULL AND end_date IS NOT NULL AND end_date >= start_date", name: "events_valid_dates"
  end

  add_check_constraint "events", "activity_director_id IS NOT NULL", name: "events_require_activity_director", validate: false

  create_table "federation_mappings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "person_id", null: false
    t.string "issuer", null: false
    t.string "subject", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["issuer", "subject"], name: "index_federation_mappings_on_issuer_and_subject", unique: true
    t.index ["person_id"], name: "index_federation_mappings_on_person_id"
  end

  create_table "friendly_id_slugs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "slug", null: false
    t.string "sluggable_type", null: false
    t.uuid "sluggable_id", null: false
    t.datetime "created_at", null: false
    t.index ["sluggable_type", "slug"], name: "index_friendly_id_slugs_on_sluggable_type_and_slug", unique: true
    t.index ["sluggable_type", "sluggable_id"], name: "index_friendly_id_slugs_on_sluggable"
  end

  create_table "meal_entries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "meal_id", null: false
    t.uuid "user_id", null: false
    t.uuid "attendee_id"
    t.uuid "request_id", null: false
    t.integer "quantity", null: false
    t.datetime "voided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["attendee_id"], name: "index_meal_entries_on_attendee_id"
    t.index ["meal_id", "attendee_id"], name: "index_meal_entries_on_meal_id_and_attendee_id", unique: true
    t.index ["meal_id", "request_id"], name: "index_meal_entries_on_meal_id_and_request_id", unique: true
    t.index ["user_id"], name: "index_meal_entries_on_user_id"
    t.check_constraint "quantity > 0 AND (attendee_id IS NULL OR quantity = 1)"
  end

  create_table "meals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "location", null: false
    t.integer "on_site", null: false
    t.integer "guests", default: 0, null: false
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_meals_on_event_id"
    t.index ["user_id"], name: "index_meals_on_user_id"
  end

  create_table "member_notes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.uuid "author_id", null: false
    t.string "classification", null: false
    t.text "note_text", null: false
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "edited_by_id"
    t.datetime "edited_at"
    t.index ["author_id"], name: "index_member_notes_on_author_id"
    t.index ["edited_by_id"], name: "index_member_notes_on_edited_by_id"
    t.index ["event_id", "person_id", "created_at"], name: "index_member_notes_on_event_id_and_person_id_and_created_at"
    t.index ["person_id"], name: "index_member_notes_on_person_id"
    t.check_constraint "classification::text = ANY (ARRAY['general'::character varying, 'senior'::character varying, 'health_services'::character varying, 'privileged'::character varying]::text[])"
  end

  create_table "people", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "capid"
    t.string "local_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "local_rank"
    t.string "local_unit"
    t.uuid "local_created_by_id"
    t.index ["capid"], name: "index_people_on_capid", unique: true
    t.index ["local_created_by_id"], name: "index_people_on_local_created_by_id"
  end

  create_table "profile_contacts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "person_id", null: false
    t.string "email"
    t.string "cell_phone"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["person_id"], name: "index_profile_contacts_on_person_id", unique: true
  end

  create_table "role_assignments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "person_id", null: false
    t.string "role", null: false
    t.string "scope_type", null: false
    t.string "orgid"
    t.uuid "event_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_role_assignments_on_event_id"
    t.index ["orgid"], name: "index_role_assignments_on_orgid"
    t.index ["person_id", "role", "orgid", "event_id"], name: "unique_person_role_per_target", unique: true, nulls_not_distinct: true
    t.index ["person_id"], name: "index_role_assignments_on_person_id"
    t.check_constraint "scope_type::text = 'global'::text AND orgid IS NULL AND event_id IS NULL OR scope_type::text = 'organization'::text AND orgid IS NOT NULL AND event_id IS NULL OR scope_type::text = 'event'::text AND orgid IS NULL AND event_id IS NOT NULL", name: "role_assignment_target"
  end

  create_table "room_key_loans", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "room_key_id", null: false
    t.uuid "person_id", null: false
    t.uuid "user_id", null: false
    t.uuid "returned_by_id"
    t.datetime "returned_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "lost_at"
    t.index ["event_id"], name: "index_room_key_loans_on_event_id"
    t.index ["person_id"], name: "index_room_key_loans_on_person_id"
    t.index ["returned_by_id"], name: "index_room_key_loans_on_returned_by_id"
    t.index ["room_key_id"], name: "index_room_key_loans_on_room_key_id"
    t.index ["room_key_id"], name: "one_open_loan_per_room_key", unique: true, where: "((returned_at IS NULL) AND (lost_at IS NULL))"
    t.index ["user_id"], name: "index_room_key_loans_on_user_id"
  end

  create_table "room_key_losses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "room_key_id", null: false
    t.uuid "room_key_loan_id"
    t.uuid "user_id", null: false
    t.uuid "found_by_id"
    t.string "key_label", null: false
    t.datetime "found_at"
    t.string "destination"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_room_key_losses_on_event_id"
    t.index ["found_by_id"], name: "index_room_key_losses_on_found_by_id"
    t.index ["room_key_id"], name: "index_room_key_losses_on_room_key_id"
    t.index ["room_key_id"], name: "one_unresolved_loss_per_key", unique: true, where: "(found_at IS NULL)"
    t.index ["room_key_loan_id"], name: "index_room_key_losses_on_room_key_loan_id", unique: true
    t.index ["user_id"], name: "index_room_key_losses_on_user_id"
  end

  create_table "room_keys", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "dorm_room_id", null: false
    t.integer "number", null: false
    t.string "tag"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "event_id, lower((tag)::text)", name: "index_room_keys_on_event_id_lower_tag", unique: true
    t.index ["dorm_room_id", "number"], name: "index_room_keys_on_dorm_room_id_and_number", unique: true
    t.index ["dorm_room_id"], name: "index_room_keys_on_dorm_room_id"
    t.index ["event_id"], name: "index_room_keys_on_event_id"
  end

  create_table "scheduled_meals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id", null: false
    t.uuid "meal_id"
    t.string "name", null: false
    t.string "location", null: false
    t.integer "guests", default: 0, null: false
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ends_at"], name: "index_scheduled_meals_on_ends_at", where: "((meal_id IS NOT NULL) AND (finished_at IS NULL))"
    t.index ["event_id"], name: "index_scheduled_meals_on_event_id"
    t.index ["meal_id"], name: "index_scheduled_meals_on_meal_id", unique: true
    t.index ["starts_at"], name: "index_scheduled_meals_on_starts_at", where: "(meal_id IS NULL)"
    t.index ["user_id"], name: "index_scheduled_meals_on_user_id"
  end

  create_table "settings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.text "value", null: false
    t.boolean "secret", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_settings_on_key", unique: true
  end

  create_table "staff_assignments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.uuid "manager_id"
    t.string "title"
    t.string "department"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "event_organization_id"
    t.uuid "event_department_id"
    t.boolean "access_approved", default: true, null: false
    t.index ["event_department_id"], name: "index_staff_assignments_on_event_department_id"
    t.index ["event_id"], name: "index_staff_assignments_on_event_id"
    t.index ["event_organization_id"], name: "index_staff_assignments_on_event_organization_id"
    t.index ["manager_id"], name: "index_staff_assignments_on_manager_id"
    t.index ["person_id"], name: "index_staff_assignments_on_person_id"
    t.check_constraint "manager_id <> id", name: "staff_cannot_manage_self"
  end

  create_table "staff_contacts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.string "email"
    t.string "cell_phone"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "person_id"], name: "index_staff_contacts_on_event_id_and_person_id", unique: true
    t.index ["person_id"], name: "index_staff_contacts_on_person_id"
  end

  create_table "staff_shirt_sizes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.string "size", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "person_id"], name: "index_staff_shirt_sizes_on_event_id_and_person_id", unique: true
    t.index ["person_id"], name: "index_staff_shirt_sizes_on_person_id"
  end

  create_table "students", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "person_id", null: false
    t.uuid "event_organization_id"
    t.string "registration_id", null: false
    t.string "registration_status", null: false
    t.string "first_name", null: false
    t.string "last_name", null: false
    t.string "grade"
    t.string "unit"
    t.string "shirt_size"
    t.boolean "slotted"
    t.text "registration_data", null: false
    t.string "registration_digest", null: false
    t.string "shirt_size_override"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "person_id"], name: "index_students_on_event_id_and_person_id", unique: true
    t.index ["event_id", "registration_id"], name: "index_students_on_event_id_and_registration_id", unique: true
    t.index ["event_id"], name: "index_students_on_event_id"
    t.index ["event_organization_id"], name: "index_students_on_event_organization_id"
    t.index ["person_id"], name: "index_students_on_person_id"
  end

  create_table "training_editions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.jsonb "minimums", null: false
    t.jsonb "lessons", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "graduation_hours", default: 34, null: false
    t.index ["name"], name: "index_training_editions_on_name", unique: true
  end

  create_table "training_sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "event_organization_id"
    t.boolean "published", default: false, null: false
    t.string "code", null: false
    t.string "title", null: false
    t.string "location"
    t.string "uniform"
    t.string "instructor"
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.integer "credit_minutes"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "additional_codes", default: [], null: false, array: true
    t.index ["event_id", "published", "starts_at"], name: "idx_on_event_id_published_starts_at_d2835bd2ec"
    t.index ["event_organization_id"], name: "index_training_sessions_on_event_organization_id"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "person_id"
    t.text "otp_secret"
    t.bigint "consumed_timestep"
    t.boolean "otp_required_for_login", default: false, null: false
    t.string "otp_backup_codes", default: [], null: false, array: true
    t.integer "otp_session_version", default: 0, null: false
    t.string "account_state", default: "enabled", null: false
    t.datetime "password_changed_at"
    t.datetime "temporary_password_expires_at"
    t.index ["account_state"], name: "index_users_on_account_state"
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["person_id"], name: "index_users_on_person_id", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
    t.check_constraint "otp_required_for_login = (otp_secret IS NOT NULL)", name: "users_otp_enrollment"
  end

  create_table "version_associations", force: :cascade do |t|
    t.uuid "version_id"
    t.string "foreign_key_name", null: false
    t.uuid "foreign_key_id"
    t.string "foreign_type"
    t.index ["foreign_key_name", "foreign_key_id", "foreign_type"], name: "index_version_associations_on_foreign_key"
    t.index ["version_id"], name: "index_version_associations_on_version_id"
  end

  create_table "versions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "whodunnit"
    t.datetime "created_at"
    t.string "item_id", null: false
    t.string "item_type", null: false
    t.string "event", null: false
    t.text "object"
    t.text "object_changes"
    t.uuid "transaction_id"
    t.string "audit_orgid"
    t.index ["audit_orgid"], name: "index_versions_on_audit_orgid", where: "(audit_orgid IS NOT NULL)"
    t.index ["created_at", "id"], name: "index_versions_on_created_at_and_id"
    t.index ["item_type", "item_id"], name: "index_versions_on_item_type_and_item_id"
    t.index ["transaction_id"], name: "index_versions_on_transaction_id"
  end

  create_table "web_performance_samples", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "recorded_at", null: false
    t.string "worker", null: false
    t.integer "seconds", null: false
    t.integer "rss_kib"
    t.integer "db_waiting", null: false
    t.jsonb "routes", null: false
    t.index ["recorded_at"], name: "index_web_performance_samples_on_recorded_at"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "apparel_exclusions", "events"
  add_foreign_key "apparel_exclusions", "people"
  add_foreign_key "arrival_windows", "events"
  add_foreign_key "attendance_checks", "events"
  add_foreign_key "attendance_checks", "users"
  add_foreign_key "attendance_entries", "attendance_checks"
  add_foreign_key "attendance_entries", "attendees"
  add_foreign_key "attendance_entries", "users"
  add_foreign_key "attendee_movements", "attendees"
  add_foreign_key "attendee_movements", "users"
  add_foreign_key "attendees", "arrival_windows"
  add_foreign_key "attendees", "arrival_windows", column: "arrived_window_id"
  add_foreign_key "attendees", "events"
  add_foreign_key "attendees", "people"
  add_foreign_key "attendees", "users", column: "sign_in_approved_by_id"
  add_foreign_key "bed_exemptions", "events"
  add_foreign_key "bed_exemptions", "people"
  add_foreign_key "dorm_beds", "dorm_rooms"
  add_foreign_key "dorm_beds", "events"
  add_foreign_key "dorm_beds", "people"
  add_foreign_key "dorm_buildings", "events"
  add_foreign_key "dorm_rooms", "dorm_buildings"
  add_foreign_key "equipment_issues", "events"
  add_foreign_key "equipment_issues", "people"
  add_foreign_key "equipment_issues", "users"
  add_foreign_key "equipment_issues", "users", column: "returned_by_id"
  add_foreign_key "event_organizations", "event_organizations", column: "parent_id"
  add_foreign_key "event_organizations", "events"
  add_foreign_key "event_permission_group_memberships", "event_permission_groups"
  add_foreign_key "event_permission_group_memberships", "people"
  add_foreign_key "event_permission_groups", "events"
  add_foreign_key "events", "people", column: "activity_director_id"
  add_foreign_key "events", "training_editions"
  add_foreign_key "meal_entries", "attendees"
  add_foreign_key "meal_entries", "meals"
  add_foreign_key "meal_entries", "users"
  add_foreign_key "meals", "events"
  add_foreign_key "meals", "users"
  add_foreign_key "member_notes", "events"
  add_foreign_key "member_notes", "people"
  add_foreign_key "member_notes", "users", column: "author_id"
  add_foreign_key "people", "users", column: "local_created_by_id"
  add_foreign_key "profile_contacts", "people"
  add_foreign_key "room_key_loans", "events"
  add_foreign_key "room_key_loans", "people"
  add_foreign_key "room_key_loans", "room_keys"
  add_foreign_key "room_key_loans", "users"
  add_foreign_key "room_key_loans", "users", column: "returned_by_id"
  add_foreign_key "room_key_losses", "events"
  add_foreign_key "room_key_losses", "room_key_loans"
  add_foreign_key "room_key_losses", "room_keys"
  add_foreign_key "room_key_losses", "users"
  add_foreign_key "room_key_losses", "users", column: "found_by_id"
  add_foreign_key "room_keys", "dorm_rooms"
  add_foreign_key "room_keys", "events"
  add_foreign_key "scheduled_meals", "events"
  add_foreign_key "scheduled_meals", "meals"
  add_foreign_key "scheduled_meals", "users"
  add_foreign_key "staff_assignments", "event_organizations"
  add_foreign_key "staff_assignments", "events"
  add_foreign_key "staff_assignments", "people"
  add_foreign_key "staff_assignments", "staff_assignments", column: "manager_id"
  add_foreign_key "staff_contacts", "events"
  add_foreign_key "staff_contacts", "people"
  add_foreign_key "staff_shirt_sizes", "events"
  add_foreign_key "staff_shirt_sizes", "people"
  add_foreign_key "students", "event_organizations"
  add_foreign_key "students", "events"
  add_foreign_key "students", "people"
  add_foreign_key "training_sessions", "event_organizations"
  add_foreign_key "training_sessions", "events"
end
