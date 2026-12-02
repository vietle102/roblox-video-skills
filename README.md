# Roblox Video Skills (`roblox-video-skills` · `v2.0.0`)

Bộ Plugin / Skill AI **gọi 1 lệnh duy nhất (`/roblox-video`)** kèm cổng chống bypass **7 tầng (`G1 -> G7`)** để sản xuất video dọc (`9:16`, `1080x1920`) chủ đề **"In This Town..." / "Ở Thị Trấn Này..."** trực tiếp trên **Roblox Studio**.

### Điểm mạnh cốt lõi
- **Chỉ 1 lệnh duy nhất `/roblox-video`:** Không bị rối bởi hàng loạt skill lẻ — gõ `/roblox-video` 1 lần là AI tự động tạo tập mới hoặc dò cổng tiếp theo để dẫn dắt trọn gói từ `G1` đến `G7`.
- **Voice-First & Bảo vệ Credit ElevenLabs (`H7`, `SC-11`, `VO-07`, `VO-08`):** Duyệt kịch bản chia đoạn `tts_blocks` (`75–240` ký tự) + `[tag]` ở `0` credit -> thu thử **đúng 1 câu mẫu** duyệt trước -> mới thu từng đoạn có lưu cache SHA-1 riêng (sửa câu nào chỉ thu lại đúng đoạn đó) -> cắt khoảng lặng + chạy Whisper `words.json` **trước khi** mở khóa dựng Roblox Studio.
- **Ánh sáng chuẩn điện ảnh `@Gneef` (`Future` v2.0 + `CombatVFXKit`):** Có sẵn file gốc `engine/place/Master_Gneef_Future_Baseplate.rbxlx` bật cứng `Lighting.Technology = Future`, `abyss_pitch_black`, nội suy màu Oklab (`evalLightingTimeline`), đèn flash có bóng (`triggerImpactFlash`), tia sáng chéo (`addCrossedLightShaft`), `NearDOF`, cộng bộ `CombatVFXKit.luau` thuần toán học (`createSlashArc`, `createLightningArc`, `createSlimeDeflectSheen`, `createWallImpactCrater`, `createRadialSpeedlines`).
- **Seamless R15/R6 & CombatAnimEngine v2.0 + Camera Pre-Roll (`90°`, `60 FPS`):** Hỗ trợ cả R6 lẫn R15 blocky liền khớp (`BodyTypeScale = 0`, `attachJointBridgeCaps`, `layeredClothingIds`, tách `SharpFaceCard` sang `Workspace.FaceCards`), `ActionPoseEngine` 15 khớp uốn lưng 3 đoạn + `Motor6D.Transform` + `registerClip`/`scrubTrack` không cần upload, `BodyAttach` vũ khí (`attachWeaponMotor`), động lực học bậc 2 (`createSecondOrder`), Sakurai hitstop (`evalCombatClocks`), đạn đạo (`evalBallisticArc`) & 2-Bone IK (`solveTwoBoneIK`), đi kèm `Camera90DegDirector` v2.0 (`LENS_FOV_90`, Dual-Clock `evalWarpedActionTime`, cắt chồng `worldTimeOffset`, `TargetGroup`, `evalTrauma6D`, 4 profile `HANDHELD_PROFILES`, Impact Frame 3 khung `evalImpactFrames`).
- **Cổng QA 5 trụ cột & Hook chống bypass (`hooks/rv_guard.py` + `scripts/rv_cli.py`):** 71 mã kiểm lỗi tự động khớp hai chiều, tách bạch vai trò `Executor != Reviewer`, kiểm chứng bằng ảnh thật qua `read_file` (`H6`).

---

## Cài đặt nhanh (Dành cho người mới / Máy mới)

### 1. Yêu cầu môi trường (Windows 10/11)
1. **Python 3.10+** & **Git**
2. **FFmpeg** (cài 1 dòng bằng PowerShell — script tự động nhận diện ngay không cần khởi động lại máy):
   ```powershell
   winget install Gyan.FFmpeg
   ```
3. **Thư viện Whisper căn chỉnh chữ (`words.json`):**
   ```powershell
   pip install -r "$env:USERPROFILE\.gemini\config\plugins\roblox-video-skills\requirements.txt"
   ```
4. **Roblox Studio + Bật MCP Server tích hợp:** Mở **Roblox Studio** -> vào mục **Assistant -> Manage MCP Servers -> bật `Enable Studio as MCP server`**.
5. *(Khi thu giọng ElevenLabs)* Đặt biến môi trường API Key (nhớ mở **cửa sổ PowerShell / Antigravity mới** sau khi đặt để nhận biến):
   ```powershell
   [Environment]::SetEnvironmentVariable("ELEVENLABS_API_KEY", "sk_...", "User")
   ```

### 2. Cài Plugin vào Google Antigravity
Chạy lệnh sau trong PowerShell để cài thẳng vào thư mục plugin của Antigravity:
```powershell
git clone https://github.com/vietle102/roblox-video-skills.git "$env:USERPROFILE\.gemini\config\plugins\roblox-video-skills"
```
Sau đó mở lại cửa sổ chat Antigravity (hoặc bật `roblox-video-skills` trong mục **Plugins**). Trong tab **Skills** sẽ chỉ hiện **1 skill duy nhất: `/roblox-video`** (kèm `hooks.json` kích hoạt tự động trên Google Antigravity) — gõ `/roblox-video` là dùng ngay!

### 3. Kiểm tra cài đặt
```powershell
python "$env:USERPROFILE\.gemini\config\plugins\roblox-video-skills\tools\doctor.py"
python "$env:USERPROFILE\.gemini\config\plugins\roblox-video-skills\tools\validate_skills.py"
```

---

## Quy trình 7 Tầng bên trong `/roblox-video` (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`)

| Cổng | Giai đoạn | Sổ tay tự động nạp ngầm | Kiểm tra bắt buộc |
| :--- | :--- | :--- | :--- |
| **`G1`** | Ý tưởng & Luật thị trấn | `g1-g2-script-and-blocks.md` | `rv_cli.py ci brief` + User duyệt `brief.md` (`0` credit) |
| **`G2`** | Chia đoạn `tts_blocks` & gắn `[tags]` | `g1-g2-script-and-blocks.md` | `SC-01..SC-11`, `VO-07` (cấm gạch nối, cấm thì thầm ngoài thoại) + `qa/tts_preview.md` (`0` credit) + User duyệt `[tags]` |
| **`G3`** | Thu mẫu `B01` -> Duyệt từng block `x1.15` | `g3-elevenlabs-playbook.md` | `VO-01..VO-08`, `H7`: `generations_count: 1`, thu `B01` (`x1.15`) -> `approve-sample` -> gửi duyệt từng block `B02..Bnn` -> `ci voice` & User duyệt |
| **`G4`** | Dựng Map, Seamless R15/R6, `CombatVFXKit` & `Future` v2.0 | `g4-world-cast-and-lighting.md` | `WD-01..WD-14` (`RigAndFaceKit` R15 `BodyTypeScale = 0` + `attachJointBridgeCaps` + `layeredClothingIds` + `FaceCards`, `abyss_pitch_black` + Oklab `evalLightingTimeline` + `CombatVFXKit`, `interactive_set_pieces` nối `evalT`, `map9x16Anchor`) + mở ảnh `cast_*.jpg` & `set_*.jpg` (`H6`) + User duyệt |
| **`G5`** | Camera Pre-Roll v2.0, Combat `ActionPoseEngine` v2.0 & `60 FPS` | `g5-direction-and-90deg-capture.md` | `SH-01..SH-16` (`LENS_FOV_90`, `evalWarpedActionTime`, `worldTimeOffset`, `TargetGroup`, `evalTrauma6D`, `HANDHELD_PROFILES`, `evalImpactFrames`, R15 15 khớp + `registerClip`/`scrubTrack` + `attachWeaponMotor` + `createSecondOrder` + `evalCombatClocks` + `evalBallisticArc` + `solveTwoBoneIK`, dải `8 FPS`) + Reviewer độc lập chấm mù 9 tiêu chí (`LG-08`, `LG-09`) |
| **`G6`** | Foley/SFX, Nhạc nền ducking & Phụ đề vàng | `g6-g7-audio-captions-delivery.md` | `AU-01..AU-05` (`-14 LUFS`, `<= -1.0 dBTP`, tối đa 3 từ/thẻ ASS) |
| **`G7`** | Cắt Sync-Flash, Xoay dọc `1080x1920` & Kiểm định | `g6-g7-audio-captions-delivery.md` | `DL-01..DL-05` + kiểm tra bảng 12 khung hình `qa/final_check.jpg` (`H6`) |

## Chạy bộ Test tự động Offline
```powershell
python -m unittest discover -s tests -v
```
