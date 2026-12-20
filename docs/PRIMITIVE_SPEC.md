# PRIMITIVE_SPEC — R3 behavioral model input: `pROMX9` in `m2_rom_*`

**Статус:** R2 static specification; модель ещё не написана и не проверена.
Vendor simulation library **не запускалась** и не входит в пакет. Это
описание требуемого поведения для независимой project-authored модели, не
копия vendor-кода.

## 1. Где нужен ровно один primitive

Статический обход 14 RTL: explicit vendor instance только `pROMX9`:

| Release RTL | Module | `pROMX9` instances |
|---|---|---:|
| `rtl/rom/rom_w0.v` | `m2_rom_w0` | 12 |
| `rtl/rom/rom_r0.v` | `m2_rom_r0` | 12 |
| `rtl/rom/rom_w1.v` | `m2_rom_w1` | 12 |
| `rtl/rom/rom_r1.v` | `m2_rom_r1` | 12 |
| **Итого** | | **48** |

`fft_bank_mem.v` (`reg[31:0] mem[0:127]`), `fft_rom_sp.v` (inferred memory с
`$readmemh`), `fft_twiddle_pre.v` (inferred arrays с `$readmemh`) —
нативные simulation arrays, **не требуют** behavioral vendor primitive.
Никакие `SDPB/DPB/MULTALU…` в RTL не инстанциируются вручную. Следовательно,
R3 пишет модель только для `pROMX9`.

## 2. Интерфейс и параметры

Vendor module declaration (для interoperability; скопирован только
интерфейс, не implementation):

```verilog
module pROMX9 (DO, AD, CLK, CE, OCE, RESET);
    parameter READ_MODE = 1'b0;
    parameter BIT_WIDTH = 36;
    parameter RESET_MODE = "SYNC";
    parameter INIT_RAM_00 = 288'h0; // ... INIT_RAM_3F, 64 params total
    input  CLK, CE, OCE, RESET;
    input  [13:0] AD;
    output [35:0] DO;
endmodule
```

| Порт | Направление/ширина | Фактическое подключение в 48 instances |
|---|---|---|
| `CLK` | input1 | общий `clk` |
| `CE` | input1 | `1'b1` |
| `OCE` | input1 | `1'b0` |
| `RESET` | input1 | `1'b0` |
| `AD` | input[13:0] | `{ad[8:0], 5'b00000}` |
| `DO` | output[35:0] | `d_s<slice>_m<segment>` |

**Все 48 instances** проверены статически: `READ_MODE=1'b0`,
`BIT_WIDTH=36`, `RESET_MODE="SYNC"`, ровно `INIT_RAM_00..INIT_RAM_3F`
(64 параметра по 288 bit) каждый, без пропусков (3072 defparam). Никаких
других значений параметров в RTL нет. R3 модели нужны только эти
зафиксированные параметры/режим; реализовывать/заявлять остальные режимы
`BIT_WIDTH=9/18`, pipeline `READ_MODE=1`, ASYNC reset не требуется.

## 3. Требуемое поведение

Для fixed configuration:

1. **Память:** 512×36 bit. `INIT_RAM_00` — младшие 288 bit общего образа,
   `INIT_RAM_3F` — старшие. Внутри `INIT_RAM_kk` слово `j=0..7` —
   `[36*j +: 36]`; слово с физическим адресом
   `w = {INIT_RAM_index[5:0], j[2:0]}` = `8*index + j`. Итого
   `w=AD[13:5]` (0..511), `AD[4:0]` в этом режиме игнорируются/равны нулю.
   Эквивалентно: hex digit order normal IEEE literal; word0 = bits35:0 of
   `INIT_RAM_00`.
2. **Чтение:** synchronous, один цикл: на `posedge CLK` при `CE=1` выход
   `DO[35:0]` получает слово памяти, адресованное `AD[13:5]`, и удерживает
   его до следующего активного clock edge. `READ_MODE=0` — bypass,
   дополнительного pipeline stage нет. В `m2_rom_*` `ad[10:9]` регистрируется
   в `seg_q`; после того же edge `dout = {s3,s2,s1,s0}` выбирает
   `m0/m1/m2` по `seg_q`, давая суммарно один cycle latency от `ad` до
   `dout[143:0]`. 
3. **OCE/RESET:** в рабочем фрагменте они константны 0; в fixed mode output
   update управляется `CE`, а не `OCE`. Vendor `RESET=0` не должен менять
   память. R3 не обязан обещать неиспользуемые режимы.
4. **Per-instance init:** каждый instance имеет свой `INIT_RAM_*`; нельзя
   подменять общим шаблоном, `$readmemh`, нулём или только первым
   instance. `pROMX9` не читает внешние hex: модель обязана использовать
   переданные Verilog parameters.
5. **X-семантика:** никакой blanket zero-init вместо отсутствующих/
   неинициализированных данных. Если бит/слово не задано параметрами или
   ещё не прочитано, он должен оставаться `X`, а не превращаться в 0;
   неизвестный адрес/CE должен распространять X предсказуемо. В этих
   четырёх ROM все 3072×288 bit заданы явно, поэтому для них после
   активного чтения X быть не должно; требование критично для KAT модели и
   для того, чтобы `armed`-маска engine flags не скрывала unrelated X.
   Нельзя инициализировать memory нулями только потому, что так проще.

## 4. Проверка R3 (KAT уже записан; vendor прогон не нужен)

Модель считается валидной только если полный `fft_shell`/engine RTL с ней
воспроизводит точные recorded эталоны, а не абстрактный smoke:

- G10 full-rate `out.txt`: **42 730 B, 4096 слов**, SHA-256
  `27578BC021C4D126BE312C158DF4A6F5D0642E9885331B064C7CD5A5AD9BBD1C`;
  `busy=3292`, `frame_cycles=2051`, `chk=fde2fdad`, `wr=24576`,
  `cycles=1239`, width checks `2048/0`.
- G3/G4: FFT **10/10**, IFFT **10/10**, `frame=2052`, `writes=24576`;
  G5 roundtrip **6/6**, `max_err=0`; G6 stress flags `1/1/1`, unloaded1024.
- G7 `33/0`; G9 `exp_ld=6`, `exp_ul=124 (0x7c)`; G11 `16/0`, flags7.
- **2052 vs 2051 не унифицировать:** six-gate TB имеет начальный зазор
  `load_valid=0`, непрерывный shell stream даёт3292/2051. Это две реальные
  точки контракта; обе обязаны совпасть.

Эталонный G10 hash — из принятого `shell/run_stream/out.txt` в SHELL
manifest, не board/top hash. Negative control R3 обязан показать FAIL на
заведомо неверном golden/initial data. До этого R3 model status =
`NOT_WRITTEN / NOT_ELABORATED`; R2 не заявляет PASS.
