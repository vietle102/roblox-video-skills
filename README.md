# Roblox Video Skills (`roblox-video-skills` · `v1.1.0`)

Bộ Plugin / Skill AI chống bypass **7 tầng (`G1 -> G7`)** để sản xuất video dọc (`9:16`, `1080x1920`) chủ đề **"In This Town..." / "Ở Thị Trấn Này..."** trực tiếp trên **Roblox Studio**.

Hợp nhất các kỹ thuật thực chiến:
- **Voice-First & Bảo vệ Credit ElevenLabs (`H7`, `SC-11`, `VO-07`, `VO-08`):** Duyệt kịch bản chia đoạn `tts_blocks` (`75–240` ký tự) + `[tag]` ở `0` credit -> thu thử **đúng 1 câu mẫu** duyệt trước -> mới thu từng đoạn có lưu cache SHA-1 riêng (sửa câu nào chỉ thu lại đúng đoạn đó) -> cắt khoảng lặng + chạy Whisper `words.json` **trước khi** mở khóa dựng Roblox Studio.
- **Ánh sáng chuẩn điện ảnh `@Gneef` (`Future` + `ShadowMap`):** Có sẵn file gốc `engine/place/Master_Gneef_Future_Baseplate.rbxlx` bật cứng `Lighting.Technology = Future`, `AvatarJointUpgrade = Disabled`, đèn `CamFill`, chặn áo hộp `Enum.Material.Fabric` giả tạo, gắn mặt `SurfaceGui 400 PPS` nét căng.
- **Quay Playtest xoay camera `90°` tốc độ `60 FPS`:** Xuất video dọc `1080x1920` thật trong vài phút thay vì chụp ảnh tĩnh hàng giờ.
- **Cổng QA 5 trụ cột & Hook chống bypass (`hooks/rv_guard.py` + `scripts/rv_cli.py`):** 62 mã kiểm lỗi tự động, tách bạch vai trò `Executor != Reviewer`, kiểm chứng bằng ảnh thật qua `read_file` (`H6`).

---

## Cài đặt nhanh (Dành cho người mới / Máy mới)

### 1. Yêu cầu môi trường (Windows 10/11)
1. **Python 3.10+** & **Git**
2. **FFmpeg** (cài 1 dòng bằng PowerShell):
   ```powershell
   winget install Gyan.FFmpeg
   ```
3. **Whisper căn chỉnh chữ (`words.json`):**
   ```powershell
   pip install faster-whisper
   ```
4. **Roblox Studio** + cài đặt **Roblox Studio MCP** trong Antigravity / Claude.
5. *(Khi thu giọng ElevenLabs)* Đặt biến môi trường API Key:
   ```powershell
   [Environment]::SetEnvironmentVariable("ELEVENLABS_API_KEY", "sk_...", "User")
   ```

### 2. Cài Plugin vào Google Antigravity
Chạy lệnh sau trong PowerShell để cài thẳng vào thư mục plugin của Antigravity:
```powershell
git clone https://github.com/vietle102/roblox-video-skills.git "$env:USERPROFILE\.gemini\config\plugins\roblox-video-skills"
```
Sau đó mở lại cửa sổ chat Antigravity (hoặc bật `roblox-video-skills` trong mục **Plugins**) — toàn bộ 7 skill, `rules/AGENTS.md` và hook chống bypass `hooks.json` sẽ tự động kích hoạt.

*(Nếu dùng **Claude Code**, clone vào `~/.claude/plugins/roblox-video-skills`)*

### 3. Kiểm tra cài đặt & Tạo tập phim đầu tiên
```powershell
# Kiểm tra Python, FFmpeg, Roblox Studio và toàn bộ 7 skill (62 luật QA)
python "$env:USERPROFILE\.gemini\config\plugins\roblox-video-skills\tools\doctor.py"
python "$env:USERPROFILE\.gemini\config\plugins\roblox-video-skills\tools\validate_skills.py"

# Khởi tạo thư mục tập phim mới (--track sprint: 42-78s | --track flagship: 120-175s)
python "$env:USERPROFILE\.gemini\config\plugins\roblox-video-skills\tools\new_episode.py" D:\Videos\ep01 --track sprint --lang vi
```

---

## Quy trình 7 Tầng Tuyến tính (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`)

| Cổng | Giai đoạn | Skill tự kích hoạt | Kiểm tra bắt buộc |
| :--- | :--- | :--- | :--- |
| **`G1`** | Ý tưởng & Luật thị trấn | `rbv-script` | `rv_cli.py ci brief` + User duyệt `brief.md` (`0` credit) |
| **`G2`** | Chia đoạn `tts_blocks` & gắn `[tags]` | `rbv-script` | `SC-01..SC-11`, `VO-07` + xuất `qa/tts_preview.md` (`0` credit) + User duyệt `[tags]` |
| **`G3`** | Thu mẫu `1` câu -> Thu từng đoạn ElevenLabs | `rbv-voice` | `VO-01..VO-08`, `H7`: Thu **1 câu mẫu** (`--mode sample`) -> `rv_cli.py voice approve-sample` -> thu từng đoạn -> Whisper `words.json` + User duyệt |
| **`G4`** | Dựng Map, Nhân vật & Ánh sáng `Future` | `rbv-world-cast` | `WD-01..WD-10` + mở ảnh `cast_*.jpg` & `set_*.jpg` (`H6`) + User duyệt |
| **`G5`** | Góc máy Player-Camera xoay `90°` & Quay `60 FPS` | `rbv-direction` | `SH-01..SH-12` + Reviewer độc lập chấm mù 9 tiêu chí (`LG-08`, `LG-09`) |
| **`G6`** | Foley/SFX, Nhạc nền ducking & Phụ đề vàng | `rbv-audio-captions` | `AU-01..AU-05` (`-14 LUFS`, `<= -1.0 dBTP`, tối đa 3 từ/thẻ ASS) |
| **`G7`** | Cắt Sync-Flash, Xoay dọc `1080x1920` & Kiểm định | `rbv-delivery` | `DL-01..DL-05` + kiểm tra bảng 12 khung hình `qa/final_check.jpg` (`H6`) |

## Chạy bộ Test tự động Offline
```powershell
python -m unittest discover -s tests -v
```
