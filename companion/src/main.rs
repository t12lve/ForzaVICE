#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod api;
mod model;
mod storage;

use eframe::egui::{
    self, Align, Color32, FontData, FontDefinitions, FontFamily, FontId, Layout, Pos2, Rect,
    Response, RichText, Rounding, Sense, Stroke, Ui, Vec2,
};
use model::{
    current_utc_season, format_int, ArchivesResponse, ForzaState, Identity, LeaderboardResponse,
    OnlineCacheForGame, OnlineCacheRow, LOCAL_PILOTS, PERKS, PRIVACY_URL_EN, PRIVACY_URL_FR,
    TERMS_URL_EN, TERMS_URL_FR,
};
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::mpsc::{self, Receiver, Sender};
use std::thread;
use std::time::{Duration, Instant, SystemTime};

// Horizon Phone exact surface & accent tokens (from app_phone.luau)
const BG: Color32 = Color32::from_rgb(8, 9, 12);
const SURFACE: Color32 = Color32::from_rgb(17, 19, 25);
const SURFACE_HI: Color32 = Color32::from_rgb(26, 29, 38);
const SURFACE_ACT: Color32 = Color32::from_rgb(38, 42, 54);
const HAIRLINE: Color32 = Color32::from_rgb(32, 35, 45);
const YELLOW: Color32 = Color32::from_rgb(236, 202, 12);
const WHITE: Color32 = Color32::from_rgb(232, 234, 240);
const MUTED: Color32 = Color32::from_rgb(122, 128, 142);
const DIM: Color32 = Color32::from_rgb(76, 82, 96);
const GREEN: Color32 = Color32::from_rgb(38, 196, 68);
const RED: Color32 = Color32::from_rgb(224, 72, 72);
const PLAYER_TINT: Color32 = Color32::from_rgb(34, 30, 12);

const FONT_REGULAR: &[u8] = include_bytes!("../../mod/forzavice/assets/fonts/Archivo-Regular.ttf");
const FONT_SEMI: &[u8] = include_bytes!("../../mod/forzavice/assets/fonts/Archivo-SemiBold.ttf");
const FONT_BOLD: &[u8] = include_bytes!("../../mod/forzavice/assets/fonts/Archivo-Bold.ttf");
const LOGO_PNG: &[u8] = include_bytes!("../../mod/forzavice/assets/icons/forzavice_logo.png");
const ICON_PNG: &[u8] = include_bytes!("../../mod/forzavice/assets/icons/app_icon.png");

fn font_regular(size: f32) -> FontId {
    FontId::new(size, FontFamily::Proportional)
}
fn font_semi(size: f32) -> FontId {
    FontId::new(size, FontFamily::Name("semi".into()))
}
fn font_bold(size: f32) -> FontId {
    FontId::new(size, FontFamily::Name("bold".into()))
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum MainTab {
    Overview,
    Perks,
    Drivers,
    Settings,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum BoardSubTab {
    Total,
    Chain,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum BoardSource {
    Online,
    Local,
    Archives,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum LegalModal {
    None,
    Privacy,
    Terms,
    Contact,
}

enum BgMsg {
    Leaderboard(Result<Option<(LeaderboardResponse, Option<String>)>, String>),
    Archives(Result<ArchivesResponse, String>),
    Registered(Result<Identity, String>),
    Submitted(Result<model::SubmitScoreResponse, String>),
    ProfileUpdated(Result<(String, bool), String>),
    GdprExported(Result<String, String>),
    Deleted(Result<(), String>),
    ContactSent(Result<String, String>),
}

struct CompanionApp {
    tab: MainTab,
    board_subtab: BoardSubTab,
    board_source: BoardSource,
    modal: LegalModal,
    search_query: String,

    storage_path: Option<PathBuf>,
    engine_label: String,
    path_input: String,
    path_verified: bool,
    integrity_ok: bool,
    last_file_mtime: Option<SystemTime>,
    last_poll: Instant,
    last_game_check: Instant,
    game_running: bool,

    state: ForzaState,
    identity: Option<Identity>,
    board: LeaderboardResponse,
    board_etag: Option<String>,
    archives: ArchivesResponse,
    my_rank_total: Option<u32>,
    my_rank_chain: Option<u32>,
    last_board_fetch: Option<Instant>,
    last_score_submit: Option<Instant>,
    last_submitted_sig: String,
    cache_dirty_for_game: bool,

    // Opt-in / profile
    reg_name: String,
    reg_age_ok: bool,
    reg_privacy_ok: bool,
    rename_input: String,
    confirm_delete: bool,

    // Contact modal
    contact_cat: String,
    contact_subject: String,
    contact_reply: String,
    contact_message: String,

    toast: Option<(String, bool, Instant)>,
    busy: bool,

    tx: Sender<BgMsg>,
    rx: Receiver<BgMsg>,
    logo_tex: Option<egui::TextureHandle>,
}

impl CompanionApp {
    fn new(cc: &eframe::CreationContext<'_>) -> Self {
        install_fonts_and_style(&cc.egui_ctx);

        let logo_tex = load_png_texture(&cc.egui_ctx, "forzavice_logo", LOGO_PNG);
        let detected = storage::detect_storage_path();
        let (storage_path, engine_label) = match detected {
            Some(d) => (Some(d.path), d.engine_label),
            None => (None, "Auto".into()),
        };

        let state = storage_path
            .as_deref()
            .and_then(|p| storage::read_forza_state(p).ok())
            .unwrap_or_default();
        let path_input = storage_path.as_ref().map(|p| p.display().to_string()).unwrap_or_default();
        let path_verified = storage_path.as_deref().map(storage::is_verified_vise_storage).unwrap_or(false);
        let integrity_ok = model::verify_season_integrity(&state, &current_utc_season());

        let identity = storage::load_identity();
        let rename_input = identity.as_ref().map(|i| i.display_name.clone()).unwrap_or_default();
        let (tx, rx) = mpsc::channel();

        let mut app = Self {
            tab: MainTab::Overview,
            board_subtab: BoardSubTab::Total,
            board_source: if identity.as_ref().map(|i| i.opted_in).unwrap_or(false) {
                BoardSource::Online
            } else {
                BoardSource::Local
            },
            modal: LegalModal::None,
            search_query: String::new(),
            storage_path,
            engine_label,
            path_input,
            path_verified,
            integrity_ok,
            last_file_mtime: None,
            last_poll: Instant::now() - Duration::from_secs(10),
            last_game_check: Instant::now() - Duration::from_secs(10),
            game_running: storage::is_game_running(),
            state,
            identity,
            board: LeaderboardResponse::default(),
            board_etag: None,
            archives: ArchivesResponse::default(),
            my_rank_total: None,
            my_rank_chain: None,
            last_board_fetch: None,
            last_score_submit: None,
            last_submitted_sig: String::new(),
            cache_dirty_for_game: false,
            reg_name: String::new(),
            reg_age_ok: false,
            reg_privacy_ok: false,
            rename_input,
            confirm_delete: false,
            contact_cat: "feedback".into(),
            contact_subject: String::new(),
            contact_reply: String::new(),
            contact_message: String::new(),
            toast: None,
            busy: false,
            tx,
            rx,
            logo_tex,
        };

        if app.is_opted_in() {
            app.trigger_fetch_leaderboard(false);
        }
        app
    }

    fn is_fr(&self) -> bool {
        self.state.lang == "fr"
    }

    fn is_opted_in(&self) -> bool {
        self.identity.as_ref().map(|i| i.opted_in).unwrap_or(false)
    }

    fn notify(&mut self, msg: impl Into<String>, is_err: bool) {
        self.toast = Some((msg.into(), is_err, Instant::now()));
    }

    fn poll_storage_and_sync(&mut self) {
        let now = Instant::now();
        if let Some((_, _, at)) = self.toast {
            if now.duration_since(at) > Duration::from_secs(6) {
                self.toast = None;
            }
        }

        if now.duration_since(self.last_game_check) >= Duration::from_secs(4) {
            self.last_game_check = now;
            let was_running = self.game_running;
            self.game_running = storage::is_game_running();
            if was_running && !self.game_running && self.cache_dirty_for_game {
                self.flush_online_cache_to_game();
            }
        }

        if now.duration_since(self.last_poll) >= Duration::from_millis(800) {
            self.last_poll = now;
            if let Some(p) = self.storage_path.clone() {
                if let Ok(meta) = std::fs::metadata(&p) {
                    let mt = meta.modified().ok();
                    if mt != self.last_file_mtime {
                        self.last_file_mtime = mt;
                        if let Ok(st) = storage::read_forza_state(&p) {
                            self.integrity_ok = model::verify_season_integrity(&st, &current_utc_season());
                            self.state = st;
                        }
                    }
                }
            }
        }

        if self.is_opted_in() {
            let need_board = self
                .last_board_fetch
                .map(|t| now.duration_since(t) >= Duration::from_secs(90))
                .unwrap_or(true);
            if need_board && !self.busy {
                self.trigger_fetch_leaderboard(false);
            }

            let cur_season = current_utc_season();
            let sig = format!(
                "{}:{}:{}:{}",
                cur_season,
                if self.state.season_id == cur_season { self.state.season_banked } else { 0 },
                if self.state.season_id == cur_season { self.state.season_best_chain } else { 0 },
                if self.state.season_id == cur_season { self.state.season_best_drift } else { 0 },
            );
            let can_submit = self
                .last_score_submit
                .map(|t| now.duration_since(t) >= Duration::from_secs(180))
                .unwrap_or(true);
            if can_submit && sig != self.last_submitted_sig && !self.busy {
                if self.state.season_id == cur_season && self.state.season_banked > 0 {
                    self.last_submitted_sig = sig;
                    self.trigger_submit_score();
                }
            }
        }
    }

    fn flush_online_cache_to_game(&mut self) {
        let Some(path) = self.storage_path.clone() else { return };
        let Some(id) = self.identity.clone() else { return };
        if !id.opted_in || self.board.season_id.is_empty() {
            return;
        }
        let cache = OnlineCacheForGame {
            opted_in: true,
            season_id: self.board.season_id.clone(),
            updated_at: self.board.updated_at,
            player_name: id.display_name.clone(),
            rank_total: self.my_rank_total,
            rank_chain: self.my_rank_chain,
            total: self
                .board
                .total
                .iter()
                .map(|e| OnlineCacheRow {
                    rank: e.rank,
                    display_name: e.display_name.clone(),
                    score: e.score,
                    is_vip: e.is_vip,
                })
                .collect(),
            chain: self
                .board
                .chain
                .iter()
                .map(|e| OnlineCacheRow {
                    rank: e.rank,
                    display_name: e.display_name.clone(),
                    score: e.score,
                    is_vip: e.is_vip,
                })
                .collect(),
        };
        if let Ok(wrote) = storage::write_online_cache_if_safe(&path, &cache) {
            if wrote {
                self.cache_dirty_for_game = false;
            }
        }
    }

    fn trigger_fetch_leaderboard(&mut self, force: bool) {
        self.last_board_fetch = Some(Instant::now());
        let tx = self.tx.clone();
        let etag = if force { None } else { self.board_etag.clone() };
        thread::spawn(move || {
            let _ = tx.send(BgMsg::Leaderboard(api::fetch_leaderboard(etag.as_deref())));
        });
    }

    fn trigger_fetch_archives(&mut self) {
        let tx = self.tx.clone();
        thread::spawn(move || {
            let _ = tx.send(BgMsg::Archives(api::fetch_archives()));
        });
    }

    fn trigger_submit_score(&mut self) {
        let Some(id) = self.identity.clone() else { return };
        let season = current_utc_season();
        self.path_verified = self.storage_path.as_deref().map(storage::is_verified_vise_storage).unwrap_or(false);
        self.integrity_ok = model::verify_season_integrity(&self.state, &season);
        if !self.path_verified {
            self.notify(
                if self.is_fr() {
                    "Soumission bloquée : le dossier sélectionné n'est pas une installation VISE/ForzaVICE vérifiée."
                } else {
                    "Submit blocked: selected path is not a verified VISE/ForzaVICE installation."
                },
                true,
            );
            return;
        }
        if !self.integrity_ok {
            self.notify(
                if self.is_fr() {
                    "Intégrité saisonnière invalide (édition manuelle détectée) — soumission bloquée."
                } else {
                    "Seasonal integrity invalid (manual edit detected) — submit blocked."
                },
                true,
            );
            return;
        }
        self.last_score_submit = Some(Instant::now());
        let st = self.state.clone();
        let tx = self.tx.clone();
        thread::spawn(move || {
            let _ = tx.send(BgMsg::Submitted(api::submit_score(&id, &st, &season)));
        });
    }

    fn drain_bg(&mut self) {
        while let Ok(msg) = self.rx.try_recv() {
            match msg {
                BgMsg::Leaderboard(res) => match res {
                    Ok(Some((board, etag))) => {
                        self.board = board;
                        self.board_etag = etag;
                        self.cache_dirty_for_game = true;
                        if !self.game_running {
                            self.flush_online_cache_to_game();
                        }
                    }
                    Ok(None) => {}
                    Err(e) => self.notify(format!("Sync: {e}"), true),
                },
                BgMsg::Archives(res) => match res {
                    Ok(a) => self.archives = a,
                    Err(e) => self.notify(format!("Archives: {e}"), true),
                },
                BgMsg::Registered(res) => {
                    self.busy = false;
                    match res {
                        Ok(id) => {
                            let _ = storage::save_identity(&id);
                            self.rename_input = id.display_name.clone();
                            self.identity = Some(id);
                            self.board_source = BoardSource::Online;
                            self.notify(
                                if self.is_fr() { "Inscrit au Top 100 saisonnier." } else { "Joined seasonal Top 100." },
                                false,
                            );
                            self.trigger_submit_score();
                            self.trigger_fetch_leaderboard(true);
                        }
                        Err(e) => self.notify(e, true),
                    }
                }
                BgMsg::Submitted(res) => match res {
                    Ok(r) => {
                        self.my_rank_total = r.rank_total;
                        self.my_rank_chain = r.rank_chain;
                        self.trigger_fetch_leaderboard(true);
                    }
                    Err(e) => self.notify(format!("Sync: {e}"), true),
                },
                BgMsg::ProfileUpdated(res) => {
                    self.busy = false;
                    match res {
                        Ok((name, opted_in)) => {
                            if let Some(id) = self.identity.as_mut() {
                                id.display_name = name.clone();
                                id.opted_in = opted_in;
                                let _ = storage::save_identity(id);
                            }
                            self.rename_input = name;
                            self.notify(if self.is_fr() { "Profil enregistré." } else { "Profile saved." }, false);
                            if opted_in {
                                self.trigger_fetch_leaderboard(true);
                            }
                        }
                        Err(e) => self.notify(e, true),
                    }
                }
                BgMsg::GdprExported(res) => {
                    self.busy = false;
                    match res {
                        Ok(json) => {
                            let out_path = storage::companion_data_dir().join("forzavice_gdpr_export.json");
                            if std::fs::write(&out_path, json).is_ok() {
                                let _ = open::that(&out_path);
                                self.notify(
                                    if self.is_fr() { "Export JSON ouvert." } else { "JSON export opened." },
                                    false,
                                );
                            }
                        }
                        Err(e) => self.notify(e, true),
                    }
                }
                BgMsg::Deleted(res) => {
                    self.busy = false;
                    self.confirm_delete = false;
                    match res {
                        Ok(()) => {
                            storage::delete_identity_file();
                            self.identity = None;
                            self.my_rank_total = None;
                            self.my_rank_chain = None;
                            self.board_source = BoardSource::Local;
                            if let Some(p) = self.storage_path.clone() {
                                let empty = OnlineCacheForGame {
                                    opted_in: false,
                                    season_id: String::new(),
                                    updated_at: 0,
                                    player_name: String::new(),
                                    rank_total: None,
                                    rank_chain: None,
                                    total: vec![],
                                    chain: vec![],
                                };
                                let _ = storage::write_online_cache_if_safe(&p, &empty);
                            }
                            self.notify(
                                if self.is_fr() { "Données supprimées définitivement." } else { "Data permanently deleted." },
                                false,
                            );
                        }
                        Err(e) => self.notify(e, true),
                    }
                }
                BgMsg::ContactSent(res) => {
                    self.busy = false;
                    match res {
                        Ok(ticket) => {
                            self.contact_subject.clear();
                            self.contact_message.clear();
                            self.modal = LegalModal::None;
                            self.notify(
                                format!("{} #{ticket}", if self.is_fr() { "Envoyé · Ticket" } else { "Sent · Ticket" }),
                                false,
                            );
                        }
                        Err(e) => self.notify(e, true),
                    }
                }
            }
        }
    }

    fn build_local_rows(&self) -> Vec<(u32, String, u64, bool, bool)> {
        let mut saved_map: HashMap<&str, (u64, u64)> = HashMap::new();
        for n in &self.state.npcs {
            saved_map.insert(n.id.as_str(), (n.total_score, n.best_chain));
        }
        let mut list: Vec<(String, u64, u64, bool, bool, bool)> = Vec::new();
        for p in LOCAL_PILOTS {
            let (tot, ch) = if p.always_last {
                (12, 12)
            } else if let Some(&(st, sc)) = saved_map.get(p.id) {
                (st.max(p.total_score), sc.max(p.best_chain))
            } else {
                (p.total_score, p.best_chain)
            };
            list.push((p.name.into(), tot, ch, false, p.is_vip, p.always_last));
        }
        let player_lbl = if self.is_fr() { "TOI" } else { "YOU" }.to_string();
        list.push((player_lbl, self.state.total_banked, self.state.best_chain, true, false, false));

        list.sort_by(|a, b| {
            a.5.cmp(&b.5)
                .then_with(|| match self.board_subtab {
                    BoardSubTab::Total => b.1.cmp(&a.1).then_with(|| b.2.cmp(&a.2)),
                    BoardSubTab::Chain => b.2.cmp(&a.2).then_with(|| b.1.cmp(&a.1)),
                })
                .then_with(|| a.0.cmp(&b.0))
        });

        list.into_iter()
            .enumerate()
            .map(|(i, (name, tot, ch, is_player, is_vip, _))| {
                let score = match self.board_subtab {
                    BoardSubTab::Total => tot,
                    BoardSubTab::Chain => ch,
                };
                ((i + 1) as u32, name, score, is_player, is_vip)
            })
            .collect()
    }

    fn local_rank(&self) -> (u32, usize) {
        let rows = self.build_local_rows();
        let total = rows.len();
        for (rank, _, _, is_player, _) in rows {
            if is_player {
                return (rank, total);
            }
        }
        (total as u32, total)
    }
}

impl eframe::App for CompanionApp {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        self.poll_storage_and_sync();
        self.drain_bg();
        ctx.request_repaint_after(Duration::from_millis(250));

        let fr = self.is_fr();

        egui::CentralPanel::default()
            .frame(egui::Frame::none().fill(BG).inner_margin(egui::Margin::symmetric(24.0, 20.0)))
            .show(ctx, |ui| {
                // Header: clean Horizon brand + minimal live dot (zero bordered pill clutter)
                ui.horizontal(|ui| {
                    if let Some(tex) = &self.logo_tex {
                        ui.image((tex.id(), Vec2::new(168.0, 35.8)));
                    } else {
                        ui.label(RichText::new("FORZAVICE").font(font_bold(24.0)).color(YELLOW));
                    }
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        let status_text = if self.game_running {
                            if fr { "En jeu" } else { "In game" }
                        } else if fr {
                            "Hors jeu"
                        } else {
                            "Standby"
                        };
                        ui.label(RichText::new(status_text).font(font_semi(12.5)).color(if self.game_running { WHITE } else { MUTED }));
                        let (dot_rect, _) = ui.allocate_exact_size(Vec2::splat(8.0), Sense::hover());
                        ui.painter().circle_filled(dot_rect.center(), 3.5, if self.game_running { GREEN } else { DIM });
                        ui.add_space(10.0);
                        ui.label(RichText::new(current_utc_season()).font(font_semi(12.5)).color(MUTED));
                    });
                });

                // Signature Horizon yellow accent bar
                ui.add_space(5.0);
                let (bar, _) = ui.allocate_exact_size(Vec2::new(64.0, 3.0), Sense::hover());
                ui.painter().rect_filled(bar, Rounding::same(1.5), YELLOW);
                ui.add_space(16.0);

                // 4-tab Horizon segmented bar (1:1 phone aesthetic, zero yellow outlines)
                egui::Frame::none()
                    .fill(SURFACE)
                    .rounding(Rounding::same(10.0))
                    .inner_margin(egui::Margin::same(4.0))
                    .show(ui, |ui| {
                        ui.columns(4, |cols| {
                            let tabs = [
                                (MainTab::Overview, if fr { "Aperçu" } else { "Overview" }),
                                (MainTab::Perks, if fr { "Atouts" } else { "Perks" }),
                                (MainTab::Drivers, if fr { "Pilotes" } else { "Drivers" }),
                                (MainTab::Settings, if fr { "Réglages" } else { "Settings" }),
                            ];
                            for (i, (t, lbl)) in tabs.into_iter().enumerate() {
                                let active = self.tab == t;
                                let (rect, resp) = cols[i].allocate_exact_size(
                                    Vec2::new(cols[i].available_width(), 34.0),
                                    Sense::click(),
                                );
                                if active {
                                    cols[i].painter().rect_filled(rect, Rounding::same(7.0), SURFACE_ACT);
                                } else if resp.hovered() {
                                    cols[i].painter().rect_filled(rect, Rounding::same(7.0), SURFACE_HI);
                                }
                                cols[i].painter().text(
                                    rect.center(),
                                    egui::Align2::CENTER_CENTER,
                                    lbl,
                                    if active { font_semi(13.5) } else { font_regular(13.5) },
                                    if active { WHITE } else { MUTED },
                                );
                                if resp.clicked() {
                                    self.tab = t;
                                }
                            }
                        });
                    });

                // Ephemeral toast (thin, unobtrusive)
                if let Some((msg, is_err, _)) = &self.toast.clone() {
                    ui.add_space(10.0);
                    let accent = if *is_err { RED } else { GREEN };
                    egui::Frame::none()
                        .fill(SURFACE)
                        .rounding(Rounding::same(8.0))
                        .inner_margin(egui::Margin::symmetric(12.0, 8.0))
                        .show(ui, |ui| {
                            ui.horizontal(|ui| {
                                let (r, _) = ui.allocate_exact_size(Vec2::new(3.0, 16.0), Sense::hover());
                                ui.painter().rect_filled(r, Rounding::same(1.5), accent);
                                ui.add_space(6.0);
                                ui.label(RichText::new(msg).font(font_regular(13.0)).color(WHITE));
                            });
                        });
                }

                ui.add_space(16.0);

                egui::ScrollArea::vertical().auto_shrink([false, false]).show(ui, |ui| {
                    match self.tab {
                        MainTab::Overview => self.ui_overview(ui, fr),
                        MainTab::Perks => self.ui_perks(ui, fr),
                        MainTab::Drivers => self.ui_drivers(ui, fr),
                        MainTab::Settings => self.ui_settings(ui, fr),
                    }
                });
            });

        // Built-in Legal & Contact Modal (works offline, zero broken links)
        if self.modal != LegalModal::None {
            self.ui_modal(ctx, fr);
        }
    }
}

impl CompanionApp {
    fn ui_overview(&mut self, ui: &mut Ui, fr: bool) {
        let cur_season = current_utc_season();
        let season_ok = self.state.season_id == cur_season;
        let s_banked = if season_ok { self.state.season_banked } else { 0 };
        let s_chain = if season_ok { self.state.season_best_chain } else { 0 };
        let (loc_rank, loc_total) = self.local_rank();

        // Hero KPI row (clean typography, no nested card-in-card borders)
        surface_group(ui, |ui| {
            ui.horizontal(|ui| {
                ui.vertical(|ui| {
                    ui.label(RichText::new(if fr { "Total cumulé" } else { "Total banked" }).font(font_semi(12.0)).color(MUTED));
                    ui.label(RichText::new(format_int(self.state.total_banked)).font(font_bold(34.0)).color(WHITE));
                });
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    ui.vertical(|ui| {
                        ui.with_layout(Layout::right_to_left(Align::Min), |ui| {
                            let rank_str = if let Some(r) = self.my_rank_total {
                                format!("#{r}")
                            } else {
                                format!("#{loc_rank}/{loc_total}")
                            };
                            ui.label(RichText::new(rank_str).font(font_bold(24.0)).color(YELLOW));
                        });
                        ui.with_layout(Layout::right_to_left(Align::Min), |ui| {
                            let lbl = if self.my_rank_total.is_some() {
                                if fr { "Rang saison" } else { "Season rank" }
                            } else if fr {
                                "Rang local"
                            } else {
                                "Local rank"
                            };
                            ui.label(RichText::new(lbl).font(font_regular(12.0)).color(MUTED));
                        });
                    });
                });
            });

            if self.is_opted_in() {
                hairline(ui);
                ui.horizontal(|ui| {
                    ui.label(RichText::new(if fr { format!("Saison {cur_season}") } else { format!("Season {cur_season}") }).font(font_semi(12.5)).color(YELLOW));
                    ui.add_space(12.0);
                    ui.label(RichText::new(format!("{}: {}", if fr { "Score" } else { "Score" }, format_int(s_banked))).font(font_regular(12.5)).color(WHITE));
                    ui.add_space(10.0);
                    ui.label(RichText::new(format!("{}: {}", if fr { "Chaîne" } else { "Chain" }, format_int(s_chain))).font(font_regular(12.5)).color(MUTED));
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        if ghost_button(ui, if fr { "Synchroniser" } else { "Sync" }).clicked() {
                            self.trigger_submit_score();
                            self.trigger_fetch_leaderboard(true);
                        }
                    });
                });
            }
        });

        ui.add_space(14.0);

        // Grouped list — mirrors Horizon Phone Overview 1:1
        surface_group(ui, |ui| {
            let mut enabled = self.state.enabled;
            ui.horizontal(|ui| {
                ui.label(RichText::new(if fr { "Compteur & prouesses" } else { "Skill counter & HUD" }).font(font_semi(14.5)).color(WHITE));
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    if pill_toggle(ui, &mut enabled, YELLOW, !self.game_running).changed() {
                        self.state.enabled = enabled;
                        if let Some(p) = self.storage_path.clone() {
                            let _ = storage::write_mod_settings_if_safe(&p, &self.state);
                        }
                    }
                });
            });
            hairline(ui);
            kv_row(ui, if fr { "Meilleure chaîne" } else { "Best chain" }, &format_int(self.state.best_chain), WHITE);
            hairline(ui);
            kv_row(ui, if fr { "Meilleur dérapage" } else { "Best drift" }, &format_int(self.state.best_drift), WHITE);
            hairline(ui);
            kv_row(ui, if fr { "Plus long saut" } else { "Best jump" }, &format!("{:.1} m", self.state.best_jump_m), WHITE);
            hairline(ui);
            kv_row(ui, if fr { "Vitesse max" } else { "Top speed" }, &format!("{} km/h", self.state.max_kmh.round() as u64), WHITE);
            hairline(ui);
            let online_val = if self.is_opted_in() {
                self.identity.as_ref().map(|i| i.display_name.as_str()).unwrap_or("ON")
            } else if fr {
                "Désactivé"
            } else {
                "Off"
            };
            kv_row(ui, if fr { "Top 100 en ligne" } else { "Online Top 100" }, online_val, if self.is_opted_in() { GREEN } else { MUTED });
        });

        if !self.is_opted_in() {
            ui.add_space(14.0);
            surface_group(ui, |ui| {
                ui.horizontal(|ui| {
                    ui.vertical(|ui| {
                        ui.label(RichText::new(if fr { "Classement saisonnier Top 100" } else { "Monthly Top 100 Leaderboard" }).font(font_semi(14.0)).color(WHITE));
                        ui.label(RichText::new(if fr { "Facultatif · Reset mensuel UTC · Zéro donnée personnelle" } else { "Optional · Monthly UTC reset · Zero personal data" }).font(font_regular(12.0)).color(MUTED));
                    });
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        if primary_button(ui, if fr { "Activer" } else { "Opt in" }).clicked() {
                            self.tab = MainTab::Settings;
                        }
                    });
                });
            });
        }
    }

    fn ui_perks(&mut self, ui: &mut Ui, fr: bool) {
        let mut changed = false;
        surface_group(ui, |ui| {
            for (idx, p) in PERKS.iter().enumerate() {
                if idx > 0 {
                    hairline(ui);
                }
                let unlocked = self.state.perks_unlocked.get(p.id).copied().unwrap_or(false);
                let mut enabled = unlocked && self.state.perks_enabled.get(p.id).copied().unwrap_or(true);

                ui.horizontal(|ui| {
                    ui.vertical(|ui| {
                        ui.label(
                            RichText::new(if fr { p.name_fr } else { p.name_en })
                                .font(font_semi(14.5))
                                .color(if unlocked { WHITE } else { MUTED }),
                        );
                        ui.label(RichText::new(if fr { p.desc_fr } else { p.desc_en }).font(font_regular(12.0)).color(MUTED));
                    });
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        if unlocked {
                            if pill_toggle(ui, &mut enabled, YELLOW, !self.game_running).changed() {
                                self.state.perks_enabled.insert(p.id.into(), enabled);
                                changed = true;
                            }
                        } else {
                            let req = format!("{} · {}", compact(p.unlock_pts), compact(p.unlock_chain));
                            ui.label(RichText::new(req).font(font_semi(12.0)).color(DIM));
                        }
                    });
                });

                if !unlocked {
                    ui.add_space(6.0);
                    let p1 = (self.state.total_banked as f32 / p.unlock_pts as f32).clamp(0.0, 1.0);
                    let p2 = (self.state.best_chain as f32 / p.unlock_chain as f32).clamp(0.0, 1.0);
                    let progress = p1.min(p2);
                    thin_progress_bar(ui, progress);
                }
            }
        });

        if changed {
            if let Some(p) = self.storage_path.clone() {
                let _ = storage::write_mod_settings_if_safe(&p, &self.state);
            }
        }
    }

    fn ui_drivers(&mut self, ui: &mut Ui, fr: bool) {
        // Clean underline switcher: Score total | Meilleure chaîne  ---  [En ligne / Local / Podiums]
        ui.horizontal(|ui| {
            if underline_tab(ui, if fr { "Score total" } else { "Total Score" }, self.board_source != BoardSource::Archives && self.board_subtab == BoardSubTab::Total) {
                if self.board_source == BoardSource::Archives {
                    self.board_source = if self.is_opted_in() { BoardSource::Online } else { BoardSource::Local };
                }
                self.board_subtab = BoardSubTab::Total;
            }
            ui.add_space(16.0);
            if underline_tab(ui, if fr { "Meilleure chaîne" } else { "Best Chain" }, self.board_source != BoardSource::Archives && self.board_subtab == BoardSubTab::Chain) {
                if self.board_source == BoardSource::Archives {
                    self.board_source = if self.is_opted_in() { BoardSource::Online } else { BoardSource::Local };
                }
                self.board_subtab = BoardSubTab::Chain;
            }
            ui.add_space(16.0);
            if underline_tab(ui, if fr { "Podiums" } else { "Podiums" }, self.board_source == BoardSource::Archives) {
                self.board_source = BoardSource::Archives;
                if self.archives.seasons.is_empty() {
                    self.trigger_fetch_archives();
                }
            }

            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                if self.board_source != BoardSource::Archives {
                    let is_on = self.board_source == BoardSource::Online;
                    let toggle_lbl = if is_on {
                        if fr { "En ligne" } else { "Online" }
                    } else {
                        "Local"
                    };
                    if ghost_button(ui, toggle_lbl).clicked() {
                        self.board_source = if is_on { BoardSource::Local } else { BoardSource::Online };
                        if self.board_source == BoardSource::Online && self.board.season_id.is_empty() {
                            self.trigger_fetch_leaderboard(true);
                        }
                    }
                    if is_on && ghost_button(ui, "↻").clicked() {
                        self.trigger_fetch_leaderboard(true);
                    }
                }
            });
        });

        ui.add_space(12.0);

        if self.board_source == BoardSource::Archives {
            surface_group(ui, |ui| {
                if self.archives.seasons.is_empty() {
                    ui.label(RichText::new(if fr { "Aucune saison terminée pour le moment. Premier archivage le 1er du mois prochain." } else { "No archived seasons yet. First podium snapshot on the 1st of next month." }).font(font_regular(13.0)).color(MUTED));
                } else {
                    for (idx, s) in self.archives.seasons.iter().enumerate() {
                        if idx > 0 { hairline(ui); }
                        ui.label(RichText::new(format!("{} {}", if fr { "Saison" } else { "Season" }, s.season_id)).font(font_bold(14.0)).color(YELLOW));
                        ui.add_space(6.0);
                        ui.columns(2, |cols| {
                            cols[0].label(RichText::new(if fr { "Score total" } else { "Total Score" }).font(font_semi(12.0)).color(MUTED));
                            for r in &s.total {
                                cols[0].label(RichText::new(format!("#{}  {}  ·  {}", r.rank, r.display_name, format_int(r.score))).font(font_regular(13.0)).color(WHITE));
                            }
                            cols[1].label(RichText::new(if fr { "Meilleure chaîne" } else { "Best Chain" }).font(font_semi(12.0)).color(MUTED));
                            for r in &s.chain {
                                cols[1].label(RichText::new(format!("#{}  {}  ·  {}", r.rank, r.display_name, format_int(r.score))).font(font_regular(13.0)).color(WHITE));
                            }
                        });
                    }
                }
            });
            return;
        }

        // Subtle search & season meta
        ui.horizontal(|ui| {
            let meta = if self.board_source == BoardSource::Online {
                if self.board.season_id.is_empty() {
                    if fr { "Top 100 mondial + #101 Kushamne" } else { "Global Top 100 + #101 Kushamne" }.to_string()
                } else {
                    format!(
                        "{} {} · {} {}",
                        if fr { "Saison" } else { "Season" },
                        self.board.season_id,
                        self.board.player_count,
                        if fr { "pilotes" } else { "drivers" }
                    )
                }
            } else if fr {
                "Classement local · PNJ & VIP".into()
            } else {
                "Local board · NPC & VIP".into()
            };
            ui.label(RichText::new(meta).font(font_regular(12.0)).color(MUTED));
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                ui.add(
                    egui::TextEdit::singleline(&mut self.search_query)
                        .hint_text(if fr { "Filtrer…" } else { "Filter…" })
                        .desired_width(140.0)
                        .margin(egui::Margin::symmetric(8.0, 5.0)),
                );
            });
        });

        ui.add_space(8.0);

        let q = self.search_query.trim().to_ascii_lowercase();
        let my_name_lower = self.identity.as_ref().map(|i| i.display_name.to_ascii_lowercase()).unwrap_or_default();

        surface_group(ui, |ui| {
            if self.board_source == BoardSource::Online {
                let list = match self.board_subtab {
                    BoardSubTab::Total => &self.board.total,
                    BoardSubTab::Chain => &self.board.chain,
                };
                if list.is_empty() {
                    ui.horizontal(|ui| {
                        ui.label(RichText::new(if fr { "Classement non chargé." } else { "Board not loaded yet." }).font(font_regular(13.0)).color(MUTED));
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            if primary_button(ui, if fr { "Charger" } else { "Load" }).clicked() {
                                self.trigger_fetch_leaderboard(true);
                            }
                        });
                    });
                } else {
                    let mut first = true;
                    for e in list {
                        if !q.is_empty() && !e.display_name.to_ascii_lowercase().contains(&q) && !e.always_last {
                            continue;
                        }
                        if !first {
                            hairline_tight(ui);
                        }
                        first = false;
                        let is_me = !my_name_lower.is_empty() && e.display_name.to_ascii_lowercase() == my_name_lower;
                        driver_row(ui, e.rank, &e.display_name, e.score, is_me, e.is_vip, e.always_last);
                    }
                }
            } else {
                let mut first = true;
                for (rank, name, score, is_player, is_vip) in self.build_local_rows() {
                    if !q.is_empty() && !name.to_ascii_lowercase().contains(&q) && name != "Kushamne" {
                        continue;
                    }
                    if !first {
                        hairline_tight(ui);
                    }
                    first = false;
                    driver_row(ui, rank, &name, score, is_player, is_vip, name == "Kushamne");
                }
            }
        });
    }

    fn ui_settings(&mut self, ui: &mut Ui, fr: bool) {
        // Section 1: Online Leaderboard & Privacy
        section_label(ui, if fr { "CLASSEMENT EN LIGNE (OPT-IN)" } else { "ONLINE LEADERBOARD (OPT-IN)" });
        surface_group(ui, |ui| {
            if let Some(id) = self.identity.clone() {
                let mut opted = id.opted_in;
                ui.horizontal(|ui| {
                    ui.vertical(|ui| {
                        ui.label(RichText::new(if fr { "Participer au Top 100" } else { "Participate in Top 100" }).font(font_semi(14.0)).color(WHITE));
                        ui.label(RichText::new(&id.player_id).font(font_regular(11.0)).color(DIM));
                    });
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        if pill_toggle(ui, &mut opted, GREEN, !self.busy).changed() {
                            self.busy = true;
                            let tx = self.tx.clone();
                            let id_c = id.clone();
                            thread::spawn(move || {
                                let _ = tx.send(BgMsg::ProfileUpdated(api::patch_profile(&id_c, None, Some(opted))));
                            });
                        }
                    });
                });

                hairline(ui);

                ui.horizontal(|ui| {
                    ui.label(RichText::new(if fr { "Pseudo" } else { "Display name" }).font(font_regular(13.5)).color(WHITE));
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        if ghost_button_enabled(ui, if fr { "Valider" } else { "Save" }, !self.busy).clicked() {
                            self.busy = true;
                            let tx = self.tx.clone();
                            let new_n = self.rename_input.clone();
                            let id_c = id.clone();
                            thread::spawn(move || {
                                let _ = tx.send(BgMsg::ProfileUpdated(api::patch_profile(&id_c, Some(&new_n), None)));
                            });
                        }
                        ui.add(egui::TextEdit::singleline(&mut self.rename_input).desired_width(160.0));
                    });
                });

                hairline(ui);

                ui.horizontal(|ui| {
                    if ghost_button_enabled(ui, if fr { "Exporter mes données (JSON)" } else { "Export my data (JSON)" }, !self.busy).clicked() {
                        self.busy = true;
                        let tx = self.tx.clone();
                        let id_c = id.clone();
                        thread::spawn(move || {
                            let _ = tx.send(BgMsg::GdprExported(api::export_gdpr_data(&id_c)));
                        });
                    }
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        let lbl = if self.confirm_delete {
                            if fr { "Confirmer suppression" } else { "Confirm deletion" }
                        } else if fr {
                            "Supprimer mon compte"
                        } else {
                            "Delete my account"
                        };
                        if danger_button(ui, lbl, !self.busy, self.confirm_delete).clicked() {
                            if !self.confirm_delete {
                                self.confirm_delete = true;
                            } else {
                                self.busy = true;
                                let tx = self.tx.clone();
                                let id_c = id.clone();
                                thread::spawn(move || {
                                    let _ = tx.send(BgMsg::Deleted(api::delete_account(&id_c)));
                                });
                            }
                        }
                    });
                });
            } else {
                ui.label(
                    RichText::new(if fr {
                        "Désactivé par défaut. Aucun appel réseau sans votre accord. Seuls votre pseudo, un UUID aléatoire et vos scores mensuels sont transmis (zéro e-mail, zéro HWID, zéro IP en base)."
                    } else {
                        "Off by default. Zero network traffic until you opt in. Only your nickname, a random UUID, and seasonal scores are sent (no email, no HWID, no IP stored)."
                    })
                    .font(font_regular(12.5))
                    .color(MUTED),
                );
                ui.add_space(10.0);

                ui.horizontal(|ui| {
                    ui.label(RichText::new(if fr { "Pseudo (3-16 car.)" } else { "Nickname (3-16 chars)" }).font(font_semi(13.0)).color(WHITE));
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        ui.add(
                            egui::TextEdit::singleline(&mut self.reg_name)
                                .hint_text(if fr { "Sans vrai nom" } else { "No real name" })
                                .desired_width(210.0),
                        );
                    });
                });
                ui.add_space(8.0);

                ui.horizontal(|ui| {
                    pill_toggle(ui, &mut self.reg_age_ok, YELLOW, true);
                    ui.add_space(6.0);
                    ui.label(RichText::new(if fr { "J'ai 18 ans ou plus (GTA VI PEGI 18)" } else { "I am 18 or older (GTA VI PEGI 18)" }).font(font_regular(12.5)).color(WHITE));
                });
                ui.add_space(6.0);
                ui.horizontal(|ui| {
                    pill_toggle(ui, &mut self.reg_privacy_ok, YELLOW, true);
                    ui.add_space(6.0);
                    ui.label(RichText::new(if fr { "J'accepte la confidentialité (RGPD) et les CGU" } else { "I accept Privacy Policy (GDPR) & Terms" }).font(font_regular(12.5)).color(WHITE));
                });

                ui.add_space(12.0);
                let can_join = !self.busy && self.reg_age_ok && self.reg_privacy_ok && self.reg_name.trim().len() >= 3;
                ui.horizontal(|ui| {
                    if primary_button_enabled(ui, if fr { "Rejoindre le Top 100" } else { "Join Top 100" }, can_join).clicked() {
                        self.busy = true;
                        let tx = self.tx.clone();
                        let name = self.reg_name.trim().to_string();
                        thread::spawn(move || {
                            let _ = tx.send(BgMsg::Registered(api::register_player(&name)));
                        });
                    }
                });
            }
        });

        ui.add_space(16.0);

        // Section 2: Mod Settings
        section_label(ui, if fr { "MOD EN JEU" } else { "IN-GAME MOD" });
        surface_group(ui, |ui| {
            let mut dirty = false;
            ui.horizontal(|ui| {
                ui.label(RichText::new(if fr { "Langue" } else { "Language" }).font(font_regular(14.0)).color(WHITE));
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    for l in ["ru", "tr", "pl", "nl", "pt", "it", "de", "es", "en", "fr"] {
                        let act = self.state.lang == l;
                        let resp = ui.add_enabled(
                            !self.game_running,
                            egui::Button::new(RichText::new(l.to_uppercase()).font(font_semi(11.0)).color(if act { BG } else { MUTED }))
                                .fill(if act { YELLOW } else { Color32::TRANSPARENT })
                                .stroke(Stroke::NONE)
                                .rounding(Rounding::same(4.0))
                                .min_size(Vec2::new(26.0, 22.0)),
                        );
                        if resp.clicked() {
                            self.state.lang = l.into();
                            dirty = true;
                        }
                    }
                });
            });
            hairline(ui);
            ui.horizontal(|ui| {
                ui.label(RichText::new(if fr { "Vibrations manette" } else { "Controller rumble" }).font(font_regular(14.0)).color(WHITE));
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    if pill_toggle(ui, &mut self.state.rumble, GREEN, !self.game_running).changed() {
                        dirty = true;
                    }
                });
            });
            hairline(ui);
            ui.horizontal(|ui| {
                ui.label(
                    RichText::new(format!(
                        "{} ({})",
                        if fr { "Dossier jeu / stockage" } else { "Game / storage path" },
                        self.engine_label
                    ))
                    .font(font_semi(12.5))
                    .color(MUTED),
                );
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    let badge_txt = if !self.path_verified {
                        if fr { "Non vérifié" } else { "Unverified" }
                    } else if !self.integrity_ok {
                        if fr { "Intégrité KO" } else { "Tampered" }
                    } else if fr {
                        "Vérifié"
                    } else {
                        "Verified"
                    };
                    let badge_col = if self.path_verified && self.integrity_ok { GREEN } else { RED };
                    ui.label(RichText::new(badge_txt).font(font_semi(11.5)).color(badge_col));
                });
            });
            ui.add_space(4.0);
            ui.horizontal(|ui| {
                ui.add(
                    egui::TextEdit::singleline(&mut self.path_input)
                        .hint_text(if fr { "Dossier lanceur ou forzavice.json" } else { "Launcher folder or forzavice.json" })
                        .desired_width(ui.available_width() - 122.0),
                );
                if ghost_button(ui, if fr { "Appliquer" } else { "Apply" }).clicked() {
                    match storage::resolve_manual_input(&self.path_input) {
                        Ok(det) => {
                            let cfg = storage::CompanionConfig {
                                launcher_dir: self.path_input.trim().to_string(),
                                game_dir: det.game_dir.clone().unwrap_or_default(),
                                engine: det.engine_label.to_ascii_lowercase(),
                                storage_path: det.path.display().to_string(),
                            };
                            let _ = storage::save_companion_config(&cfg);
                            self.path_verified = storage::is_verified_vise_storage(&det.path);
                            self.engine_label = det.engine_label;
                            self.path_input = det.path.display().to_string();
                            self.storage_path = Some(det.path.clone());
                            self.last_file_mtime = None;
                            if let Ok(st) = storage::read_forza_state(&det.path) {
                                self.integrity_ok = model::verify_season_integrity(&st, &current_utc_season());
                                self.state = st;
                            }
                            self.notify(
                                if fr { "Chemin mis à jour." } else { "Path updated." },
                                !self.path_verified,
                            );
                        }
                        Err(e) => self.notify(e, true),
                    }
                }
                if ghost_button(ui, "Auto").clicked() {
                    storage::clear_companion_config();
                    if let Some(det) = storage::detect_storage_path() {
                        self.path_verified = storage::is_verified_vise_storage(&det.path);
                        self.engine_label = det.engine_label;
                        self.path_input = det.path.display().to_string();
                        self.storage_path = Some(det.path.clone());
                        self.last_file_mtime = None;
                        if let Ok(st) = storage::read_forza_state(&det.path) {
                            self.integrity_ok = model::verify_season_integrity(&st, &current_utc_season());
                            self.state = st;
                        }
                        self.notify(if fr { "Détection auto restaurée." } else { "Auto-detection restored." }, false);
                    } else {
                        self.notify(if fr { "Lanceur Tequila non trouvé." } else { "Tequila launcher not found." }, true);
                    }
                }
            });
            if self.game_running {
                ui.add_space(4.0);
                ui.label(RichText::new(if fr { "Lecture seule active pendant que GTA VI tourne." } else { "Read-only while GTA VI is running." }).font(font_regular(11.5)).color(YELLOW));
            }
            if !self.integrity_ok {
                ui.add_space(4.0);
                ui.label(RichText::new(if fr { "Signature saisonnière invalide (édition manuelle détectée) : soumission en ligne bloquée." } else { "Invalid seasonal signature (manual edit detected): online submit blocked." }).font(font_regular(11.5)).color(RED));
            }
            if dirty {
                if let Some(p) = self.storage_path.clone() {
                    let _ = storage::write_mod_settings_if_safe(&p, &self.state);
                }
            }
        });

        ui.add_space(16.0);

        // Section 3: Legal & Contact (opens cleanly in-app — zero dead links)
        section_label(ui, if fr { "LÉGAL & CONTACT" } else { "LEGAL & CONTACT" });
        surface_group(ui, |ui| {
            if link_row(ui, if fr { "Politique de confidentialité (RGPD)" } else { "Privacy Policy (GDPR)" }) {
                self.modal = LegalModal::Privacy;
            }
            hairline(ui);
            if link_row(ui, if fr { "Conditions d'utilisation & Mentions" } else { "Terms of Use & Legal Notice" }) {
                self.modal = LegalModal::Terms;
            }
            hairline(ui);
            if link_row(ui, if fr { "Formulaire de contact confidentiel" } else { "Private Contact Form" }) {
                self.modal = LegalModal::Contact;
            }
        });
    }

    fn ui_modal(&mut self, ctx: &egui::Context, fr: bool) {
        let title = match self.modal {
            LegalModal::Privacy => if fr { "Confidentialité (RGPD)" } else { "Privacy Policy (GDPR)" },
            LegalModal::Terms => if fr { "Conditions d'utilisation" } else { "Terms of Use" },
            LegalModal::Contact => if fr { "Contact ForzaVICE" } else { "Contact ForzaVICE" },
            LegalModal::None => return,
        };

        let mut open = true;
        egui::Window::new(RichText::new(title).font(font_bold(15.0)).color(WHITE))
            .open(&mut open)
            .collapsible(false)
            .resizable(false)
            .anchor(egui::Align2::CENTER_CENTER, Vec2::ZERO)
            .fixed_size(Vec2::new(470.0, 440.0))
            .frame(
                egui::Frame::window(&ctx.style())
                    .fill(SURFACE)
                    .stroke(Stroke::new(1.0_f32, HAIRLINE))
                    .rounding(Rounding::same(12.0))
                    .inner_margin(egui::Margin::same(18.0)),
            )
            .show(ctx, |ui| {
                egui::ScrollArea::vertical().max_height(355.0).show(ui, |ui| match self.modal {
                    LegalModal::Privacy => {
                        let body = if fr {
                            "Version consentement : 2026-12-v1\n\n\
                            1. Hors-ligne par défaut (Art. 6(1)(a) RGPD)\n\
                            Le mod en jeu ne fait aucun appel réseau. Le classement Top 100 est strictement opt-in (18+).\n\n\
                            2. Données collectées (uniquement si Opt-in ON)\n\
                            • Identifiant aléatoire (UUID)\n\
                            • Pseudo public choisi (ne saisissez pas votre vrai nom)\n\
                            • Statistiques saisonnières ForzaVICE & version du mod\n\
                            • Jamais collecté : e-mail, nom réel, HWID, sauvegardes .sav, ni IP en base.\n\n\
                            3. Hébergement & Conservation\n\
                            Cloudflare Workers + D1 SQLite (région Europe de l'Ouest — WEUR, DPF/CCT). Reset mensuel UTC. Purge auto des scores et comptes inactifs après 12 mois (90 jours pour le formulaire contact).\n\n\
                            4. Vos droits (Art. 15, 16, 17, 20)\n\
                            Export JSON, renommage, opt-out et suppression immédiate disponibles dans Réglages. Réclamation possible auprès de la CNIL (cnil.fr)."
                        } else {
                            "Consent version: 2026-12-v1\n\n\
                            1. Offline by default (Art. 6(1)(a) GDPR)\n\
                            The in-game mod makes zero network requests. Online Top 100 is strictly opt-in (18+).\n\n\
                            2. Data collected (only if Opt-in ON)\n\
                            • Random UUID\n\
                            • Chosen public display name (do not use your real name)\n\
                            • Seasonal ForzaVICE scores & mod version\n\
                            • Never collected: email, real name, HWID, .sav files, or IPs in DB.\n\n\
                            3. Hosting & Retention\n\
                            Cloudflare Workers + D1 SQLite (Western Europe — WEUR, DPF/SCC). Monthly UTC reset. Auto-purge after 12 months of inactivity (90 days for contact messages).\n\n\
                            4. Your Rights (Art. 15, 16, 17, 20)\n\
                            JSON export, rename, opt-out, and instant permanent deletion are built right into Settings. You may lodge a complaint with your local EU supervisory authority."
                        };
                        ui.label(RichText::new(body).font(font_regular(12.5)).color(WHITE));
                        ui.add_space(10.0);
                        if ghost_button(ui, if fr { "Ouvrir sur le web" } else { "Open web version" }).clicked() {
                            let _ = open::that(if fr { PRIVACY_URL_FR } else { PRIVACY_URL_EN });
                        }
                    }
                    LegalModal::Terms => {
                        let body = if fr {
                            "1. Non-affiliation\n\
                            ForzaVICE est un mod communautaire gratuit, open-source (GPL-3.0) et non commercial. Sans lien avec Rockstar Games, Take-Two Interactive, Microsoft ou Playground Games.\n\n\
                            2. Mode solo uniquement\n\
                            Destiné exclusivement au mode histoire hors-ligne via VISE.\n\n\
                            3. Fair-play & Top 101\n\
                            Reset mensuel global le 1er à 00:00 UTC. Top 100 joueurs réels + #101 Kushamne (12). Pseudos haineux/illégaux et édition de sauvegarde interdits (retrait sans préavis).\n\n\
                            4. Service bénévole\n\
                            Fourni en l'état, sans garantie SLA, sur infrastructure gratuite."
                        } else {
                            "1. Non-affiliation\n\
                            ForzaVICE is a free, open-source (GPL-3.0), non-commercial fan mod. Not affiliated with Rockstar Games, Take-Two Interactive, Microsoft, or Playground Games.\n\n\
                            2. Single-player only\n\
                            Strictly for offline story mode via VISE.\n\n\
                            3. Fair Play & Top 101\n\
                            Global monthly reset on the 1st at 00:00 UTC. Top 100 real drivers + #101 Kushamne (12). Abusive nicknames and save editing are prohibited (removal without notice).\n\n\
                            4. Volunteer Service\n\
                            Provided AS-IS with no SLA on a free infrastructure tier."
                        };
                        ui.label(RichText::new(body).font(font_regular(12.5)).color(WHITE));
                        ui.add_space(10.0);
                        if ghost_button(ui, if fr { "Ouvrir sur le web" } else { "Open web version" }).clicked() {
                            let _ = open::that(if fr { TERMS_URL_FR } else { TERMS_URL_EN });
                        }
                    }
                    LegalModal::Contact => {
                        ui.label(RichText::new(if fr { "Message transmis au mainteneur sans exposer d'adresse personnelle." } else { "Forwarded privately to the maintainer without exposing personal emails." }).font(font_regular(12.0)).color(MUTED));
                        ui.add_space(8.0);
                        ui.horizontal(|ui| {
                            for (code, lbl) in [
                                ("gdpr", "RGPD"),
                                ("report", if fr { "Signalement" } else { "Report" }),
                                ("bug", "Bug"),
                                ("feedback", if fr { "Retour" } else { "Feedback" }),
                            ] {
                                let act = self.contact_cat == code;
                                if ui.add(
                                    egui::Button::new(RichText::new(lbl).font(font_semi(12.0)).color(if act { BG } else { MUTED }))
                                        .fill(if act { YELLOW } else { SURFACE_HI })
                                        .stroke(Stroke::NONE)
                                        .rounding(Rounding::same(5.0)),
                                ).clicked() {
                                    self.contact_cat = code.into();
                                }
                            }
                        });
                        ui.add_space(8.0);
                        ui.add(egui::TextEdit::singleline(&mut self.contact_subject).hint_text(if fr { "Objet *" } else { "Subject *" }).desired_width(f32::INFINITY));
                        ui.add_space(6.0);
                        ui.add(egui::TextEdit::singleline(&mut self.contact_reply).hint_text(if fr { "Votre e-mail (facultatif, pour réponse)" } else { "Your email (optional, for reply)" }).desired_width(f32::INFINITY));
                        ui.add_space(6.0);
                        ui.add(egui::TextEdit::multiline(&mut self.contact_message).hint_text(if fr { "Votre message (10 car. min) *" } else { "Your message (10+ chars) *" }).desired_rows(6).desired_width(f32::INFINITY));
                        ui.add_space(10.0);
                        let ok = !self.busy && self.contact_subject.trim().len() >= 3 && self.contact_message.trim().len() >= 10;
                        if primary_button_enabled(ui, if fr { "Envoyer" } else { "Send" }, ok).clicked() {
                            self.busy = true;
                            let tx = self.tx.clone();
                            let cat = self.contact_cat.clone();
                            let subj = self.contact_subject.trim().to_string();
                            let rep = self.contact_reply.trim().to_string();
                            let pid = self.identity.as_ref().map(|i| i.player_id.clone());
                            let msg = self.contact_message.trim().to_string();
                            thread::spawn(move || {
                                let _ = tx.send(BgMsg::ContactSent(api::send_contact(&cat, &subj, &rep, pid.as_deref(), &msg)));
                            });
                        }
                    }
                    LegalModal::None => {}
                });
            });

        if !open {
            self.modal = LegalModal::None;
        }
    }
}

// --- Custom minimal Horizon primitives (zero default egui chrome) ---

fn section_label(ui: &mut Ui, text: &str) {
    ui.label(RichText::new(text).font(font_semi(11.0)).color(MUTED));
    ui.add_space(6.0);
}

fn surface_group(ui: &mut Ui, content: impl FnOnce(&mut Ui)) {
    egui::Frame::none()
        .fill(SURFACE)
        .rounding(Rounding::same(12.0))
        .inner_margin(egui::Margin::symmetric(16.0, 14.0))
        .show(ui, content);
}

fn hairline(ui: &mut Ui) {
    ui.add_space(9.0);
    let (r, _) = ui.allocate_exact_size(Vec2::new(ui.available_width(), 1.0), Sense::hover());
    ui.painter().rect_filled(r, Rounding::ZERO, HAIRLINE);
    ui.add_space(9.0);
}

fn hairline_tight(ui: &mut Ui) {
    let (r, _) = ui.allocate_exact_size(Vec2::new(ui.available_width(), 1.0), Sense::hover());
    ui.painter().rect_filled(r, Rounding::ZERO, HAIRLINE);
}

fn kv_row(ui: &mut Ui, label: &str, value: &str, value_col: Color32) {
    ui.horizontal(|ui| {
        ui.label(RichText::new(label).font(font_regular(14.0)).color(WHITE));
        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
            ui.label(RichText::new(value).font(font_semi(14.0)).color(value_col));
        });
    });
}

fn link_row(ui: &mut Ui, label: &str) -> bool {
    let (rect, resp) = ui.allocate_exact_size(Vec2::new(ui.available_width(), 24.0), Sense::click());
    let col = if resp.hovered() { YELLOW } else { WHITE };
    ui.painter().text(
        Pos2::new(rect.left(), rect.center().y),
        egui::Align2::LEFT_CENTER,
        label,
        font_regular(14.0),
        col,
    );
    ui.painter().text(
        Pos2::new(rect.right(), rect.center().y),
        egui::Align2::RIGHT_CENTER,
        "›",
        font_bold(16.0),
        if resp.hovered() { YELLOW } else { DIM },
    );
    resp.clicked()
}

fn driver_row(ui: &mut Ui, rank: u32, name: &str, score: u64, is_player: bool, is_vip: bool, is_kushamne: bool) {
    let (rect, _) = ui.allocate_exact_size(Vec2::new(ui.available_width(), 34.0), Sense::hover());
    let p = ui.painter();
    if is_player {
        p.rect_filled(rect, Rounding::same(6.0), PLAYER_TINT);
        let bar = Rect::from_min_size(Pos2::new(rect.left(), rect.top() + 6.0), Vec2::new(3.0, rect.height() - 12.0));
        p.rect_filled(bar, Rounding::same(1.5), YELLOW);
    }
    let rank_col = if rank <= 3 || is_player { YELLOW } else if is_kushamne { DIM } else { MUTED };
    p.text(
        Pos2::new(rect.left() + 10.0, rect.center().y),
        egui::Align2::LEFT_CENTER,
        format!("{rank}"),
        font_bold(13.5),
        rank_col,
    );
    let name_col = if is_player { YELLOW } else if is_kushamne { MUTED } else { WHITE };
    let galley = p.layout_no_wrap(name.to_string(), if is_player { font_bold(14.0) } else { font_semi(14.0) }, name_col);
    let name_w = galley.size().x;
    p.galley(Pos2::new(rect.left() + 46.0, rect.center().y - galley.size().y * 0.5), galley, name_col);

    if is_vip {
        p.text(
            Pos2::new(rect.left() + 54.0 + name_w, rect.center().y),
            egui::Align2::LEFT_CENTER,
            "VIP",
            font_bold(10.0),
            YELLOW,
        );
    }

    p.text(
        Pos2::new(rect.right() - 6.0, rect.center().y),
        egui::Align2::RIGHT_CENTER,
        format_int(score),
        font_bold(14.0),
        if is_player { YELLOW } else if is_kushamne { MUTED } else { WHITE },
    );
}

fn underline_tab(ui: &mut Ui, label: &str, active: bool) -> bool {
    let font = if active { font_bold(14.0) } else { font_semi(14.0) };
    let galley = ui.painter().layout_no_wrap(label.to_string(), font, WHITE);
    let (rect, resp) = ui.allocate_exact_size(Vec2::new(galley.size().x + 4.0, 28.0), Sense::click());
    let col = if active { WHITE } else if resp.hovered() { WHITE } else { MUTED };
    ui.painter().text(Pos2::new(rect.center().x, rect.top() + 10.0), egui::Align2::CENTER_CENTER, label, if active { font_bold(14.0) } else { font_semi(14.0) }, col);
    if active {
        let bar = Rect::from_min_size(Pos2::new(rect.left(), rect.bottom() - 2.5), Vec2::new(rect.width(), 2.5));
        ui.painter().rect_filled(bar, Rounding::same(1.5), YELLOW);
    }
    resp.clicked()
}

fn pill_toggle(ui: &mut Ui, on: &mut bool, active_col: Color32, enabled: bool) -> Response {
    let desired = Vec2::new(40.0, 22.0);
    let (rect, mut resp) = ui.allocate_exact_size(desired, if enabled { Sense::click() } else { Sense::hover() });
    if enabled && resp.clicked() {
        *on = !*on;
        resp.mark_changed();
    }
    let how_on = ui.ctx().animate_bool(resp.id, *on);
    let bg = if *on {
        if enabled { active_col } else { active_col.linear_multiply(0.45) }
    } else {
        SURFACE_ACT
    };
    let r = rect.height() * 0.5;
    ui.painter().rect_filled(rect, Rounding::same(r), bg);
    let knob_x = egui::lerp((rect.left() + r)..=(rect.right() - r), how_on);
    let knob_col = if *on && active_col == YELLOW { BG } else { WHITE };
    ui.painter().circle_filled(Pos2::new(knob_x, rect.center().y), r - 3.0, knob_col);
    resp
}

fn thin_progress_bar(ui: &mut Ui, pct: f32) {
    let (rect, _) = ui.allocate_exact_size(Vec2::new(ui.available_width(), 4.0), Sense::hover());
    ui.painter().rect_filled(rect, Rounding::same(2.0), SURFACE_ACT);
    if pct > 0.005 {
        let fill = Rect::from_min_size(rect.min, Vec2::new(rect.width() * pct.clamp(0.0, 1.0), rect.height()));
        ui.painter().rect_filled(fill, Rounding::same(2.0), YELLOW);
    }
}

fn primary_button(ui: &mut Ui, text: &str) -> Response {
    primary_button_enabled(ui, text, true)
}

fn primary_button_enabled(ui: &mut Ui, text: &str, enabled: bool) -> Response {
    ui.add_enabled(
        enabled,
        egui::Button::new(RichText::new(text).font(font_bold(13.0)).color(BG))
            .fill(YELLOW)
            .stroke(Stroke::NONE)
            .rounding(Rounding::same(7.0))
            .min_size(Vec2::new(0.0, 32.0)),
    )
}

fn ghost_button(ui: &mut Ui, text: &str) -> Response {
    ghost_button_enabled(ui, text, true)
}

fn ghost_button_enabled(ui: &mut Ui, text: &str, enabled: bool) -> Response {
    ui.add_enabled(
        enabled,
        egui::Button::new(RichText::new(text).font(font_semi(12.5)).color(WHITE))
            .fill(SURFACE_HI)
            .stroke(Stroke::NONE)
            .rounding(Rounding::same(6.0))
            .min_size(Vec2::new(0.0, 28.0)),
    )
}

fn danger_button(ui: &mut Ui, text: &str, enabled: bool, armed: bool) -> Response {
    ui.add_enabled(
        enabled,
        egui::Button::new(RichText::new(text).font(font_semi(12.5)).color(if armed { WHITE } else { RED }))
            .fill(if armed { RED } else { Color32::from_rgb(42, 18, 22) })
            .stroke(Stroke::NONE)
            .rounding(Rounding::same(6.0))
            .min_size(Vec2::new(0.0, 28.0)),
    )
}

fn compact(n: u64) -> String {
    if n >= 1_000_000 {
        let m = n as f64 / 1_000_000.0;
        if (m - m.round()).abs() < 0.05 { format!("{}M", m.round() as u64) } else { format!("{m:.1}M") }
    } else if n >= 1_000 {
        format!("{}k", (n + 500) / 1_000)
    } else {
        n.to_string()
    }
}

fn install_fonts_and_style(ctx: &egui::Context) {
    let mut fonts = FontDefinitions::default();
    fonts.font_data.insert("archivo_regular".into(), FontData::from_static(FONT_REGULAR));
    fonts.font_data.insert("archivo_semi".into(), FontData::from_static(FONT_SEMI));
    fonts.font_data.insert("archivo_bold".into(), FontData::from_static(FONT_BOLD));

    fonts.families.entry(FontFamily::Proportional).or_default().insert(0, "archivo_regular".into());
    fonts.families.insert(FontFamily::Name("semi".into()), vec!["archivo_semi".into(), "archivo_regular".into()]);
    fonts.families.insert(FontFamily::Name("bold".into()), vec!["archivo_bold".into(), "archivo_semi".into()]);
    ctx.set_fonts(fonts);

    let mut visuals = egui::Visuals::dark();
    visuals.window_fill = SURFACE;
    visuals.panel_fill = BG;
    visuals.extreme_bg_color = BG;
    visuals.faint_bg_color = SURFACE_HI;
    visuals.widgets.inactive.bg_fill = SURFACE_HI;
    visuals.widgets.inactive.bg_stroke = Stroke::new(1.0_f32, HAIRLINE);
    visuals.widgets.inactive.rounding = Rounding::same(6.0);
    visuals.widgets.hovered.bg_fill = SURFACE_ACT;
    visuals.widgets.hovered.bg_stroke = Stroke::new(1.0_f32, DIM);
    visuals.widgets.active.bg_stroke = Stroke::new(1.0_f32, YELLOW);
    visuals.selection.bg_fill = Color32::from_rgba_unmultiplied(236, 202, 12, 45);
    visuals.selection.stroke = Stroke::new(1.0_f32, YELLOW);
    ctx.set_visuals(visuals);
}

fn load_png_texture(ctx: &egui::Context, name: &str, bytes: &[u8]) -> Option<egui::TextureHandle> {
    let img = image::load_from_memory(bytes).ok()?.to_rgba8();
    let size = [img.width() as usize, img.height() as usize];
    let color_img = egui::ColorImage::from_rgba_unmultiplied(size, img.as_raw());
    Some(ctx.load_texture(name, color_img, egui::TextureOptions::LINEAR))
}

fn load_window_icon() -> Option<egui::IconData> {
    let img = image::load_from_memory(ICON_PNG).ok()?.to_rgba8();
    Some(egui::IconData {
        width: img.width(),
        height: img.height(),
        rgba: img.into_raw(),
    })
}

fn main() -> eframe::Result<()> {
    let mut viewport = egui::ViewportBuilder::default()
        .with_title("ForzaVICE — Horizon")
        .with_inner_size([560.0, 740.0])
        .with_min_inner_size([480.0, 600.0]);
    if let Some(icon) = load_window_icon() {
        viewport = viewport.with_icon(icon);
    }
    let options = eframe::NativeOptions {
        viewport,
        ..Default::default()
    };
    eframe::run_native(
        "ForzaVICE Companion",
        options,
        Box::new(|cc| Ok(Box::new(CompanionApp::new(cc)))),
    )
}
