# 🎙️ 麻将大师 · 语音包与牌桌音效替換指南 (v4.1.0)

本目录存放 **纯原生 App (`mahjong_app/assets/audio/`)** 与 **网页版 (`audio/`)** 共用的全部高品质静态 MP3 音效与四家独立角色语音包。  
**你可以随时用自己与朋友的真实手机录音，或从爱给网 / Freesound 下载的真实音效直接覆盖同名 `.mp3` 文件，重新编译/刷新即刻生效！**

---

## 1. 四家角色语音目录 (`voice/v0` ~ `voice/v3`)

| 目录 | 对应座位 | 默认角色声线 |
| :--- | :--- | :--- |
| `voice/v0/` | 东家（默认自己 / 0号位） | 爽朗女声 (`XiaoxiaoNeural` 雀馆混音版) |
| `voice/v1/` | 南家（雀神阿强 / 1号位） | 霸气男声 (`YunjianNeural` 热血混音版) |
| `voice/v2/` | 西家（千王小美 / 2号位） | 俏皮女生 (`XiaoyiNeural` 灵动混音版) |
| `voice/v3/` | 北家（稳健老王 / 3号位） | 沉稳大叔 (`YunyangNeural` 醇厚混音版) |

### 每个角色目录内的文件命名对照表：

#### 🎬 吃 / 碰 / 杠 / 胡 动作叫牌（9 个）
- `act_chi.mp3` — 吃！
- `act_peng.mp3` — 碰！
- `act_gang.mp3` — 杠！
- `act_angang.mp3` — 暗杠！
- `act_bugang.mp3` — 补杠！
- `act_hu.mp3` — 胡啦！
- `act_zimo.mp3` — 自摸啦！
- `act_tianhu.mp3` — 四飞天胡！
- `act_flower.mp3` — 花杠！

#### 💬 快捷吐槽语音（6 个）
- `phrase_0.mp3` — 快点出牌啊，花儿都谢了！
- `phrase_1.mp3` — 手气太旺了，谁来挡我？
- `phrase_2.mp3` — 碰得漂亮！多谢各位！
- `phrase_3.mp3` — 这把我要自摸，通通给钱！
- `phrase_4.mp3` — 不要慌，牌局才刚刚开始。
- `phrase_5.mp3` — 这牌也能点炮？太可惜了！

#### 🏆 荣耀牌型播报（13 个）
- `pat_sifeitianhu.mp3`（四飞天胡）、`pat_tianhu.mp3`（天胡）、`pat_sifeiqiju.mp3`（四飞齐聚）
- `pat_shisanyao.mp3`（十三幺）、`pat_ziyise.mp3`（字一色）、`pat_qingyise.mp3`（清一色）
- `pat_dasanyuan.mp3`（大三元）、`pat_haohuaqidui.mp3`（豪华七对）、`pat_qiduizi.mp3`（七对子）
- `pat_hunyise.mp3`（混一色）、`pat_pengpenghu.mp3`（碰碰胡）、`pat_gangshangkaihua.mp3`（杠上开花）、`pat_haidilaoyue.mp3`（海底捞月）

#### 🀄 34 张报牌语音 (`tile_0.mp3` ~ `tile_33.mp3`)
- `tile_0.mp3` ~ `tile_8.mp3`：一万 ~ 九万
- `tile_9.mp3` ~ `tile_17.mp3`：一条 ~ 九条
- `tile_18.mp3` ~ `tile_26.mp3`：一筒 ~ 九筒
- `tile_27.mp3` ~ `tile_30.mp3`：东风、南风、西风、北风
- `tile_31.mp3` ~ `tile_33.mp3`：红中、发财、白板

---

## 2. 牌桌三层物理音效 (`sfx/`)

- `tile_drop.mp3` — 骨瓷扣桌打牌（拍桌+回弹）
- `tile_click.mp3` — 选牌轻敲
- `tile_draw.mp3` — 摸牌轻滑
- `shuffle.mp3` — 开局洗牌哗啦声
- `chi.mp3` — 吃牌三层混音（双骨牌 + 竹板 + 古筝滑音）
- `peng.mp3` — 碰牌三层混音（重扣双牌 + 中国堂鼓 + 清钟）
- `gang.mp3` — 杠牌三层混音（三连扣牌 + 双击战鼓 + 铜锣鈸）
- `hu.mp3` / `zimo.mp3` / `tianhu.mp3` — 胡牌/自摸/四飞天胡（大铜锣 + 古筝扫弦 + 金币雨）
- `flower.mp3` / `coin.mp3` / `tick.mp3` / `forbidden.mp3` / `button.mp3`
- `bgm_guzheng.mp3` — 江南古筝五声循环背景音乐
