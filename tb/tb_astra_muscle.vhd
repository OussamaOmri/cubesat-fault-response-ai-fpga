library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.astra_pkg.all;

-- End-to-end scenarios on the real 921600 baud timing (CPB = 109). Timeouts are shortened:
-- brain-silent timeout 2 ms, hold time 1 ms, status period 0.5 ms.
entity tb_astra_muscle is end;

architecture sim of tb_astra_muscle is
  constant CLK_P  : time := 10 ns;
  constant CPB    : positive := 109;
  constant T_OUT  : positive := 200_000;
  constant HOLD   : positive := 100_000;
  constant ST_PER : positive := 50_000;
  constant GAP    : natural := 21_000;                 -- clocks between frames (frame itself is 8720)
  type frame_t is array (0 to 7) of std_logic_vector(7 downto 0);
  type st_log_t is array (0 to 63) of state_t;

  signal clk : std_logic := '0';
  signal rst : std_logic := '0';
  signal brain_rx, telem_rx : std_logic := '1';
  signal brain_tx : std_logic;
  signal rail_mask : std_logic_vector(3 downto 0);
  signal state : state_t;

  signal t_stop : time := 0 ns;                         -- start of the stop bit of the last frame's CRC byte
  signal t_rail : time := 0 ns;
  signal n_rail : natural := 0;
  signal n_st : natural := 0;
  signal st_log : st_log_t := (others => NORMAL);
  signal scenario : character := ' ';
  signal watch : boolean := false;
  signal bad_rail : boolean := false;

  signal s_data : std_logic_vector(7 downto 0);
  signal s_valid, s_ferr, s_ok, s_crc : std_logic;
  signal s_payload, last_status : std_logic_vector(47 downto 0) := (others => '0');
  signal n_status : natural := 0;

  function crc_f(f : frame_t) return std_logic_vector is
    variable c : std_logic_vector(7 downto 0) := x"00";
  begin
    for i in 1 to 6 loop c := crc8_update(c, f(i)); end loop;
    return c;
  end function;

  function mk_assess(seq, sev, cls, rsk, hor : natural; typ : natural := 1; bad : boolean := false) return frame_t is
    variable f : frame_t;
  begin
    f(0) := SOF_ASSESS; f(1) := x"1" & std_logic_vector(to_unsigned(typ, 4));
    f(2) := std_logic_vector(to_unsigned(seq mod 256, 8)); f(3) := std_logic_vector(to_unsigned(sev, 8));
    f(4) := std_logic_vector(to_unsigned(cls, 8)); f(5) := std_logic_vector(to_unsigned(rsk, 8));
    f(6) := std_logic_vector(to_unsigned(hor, 8));
    f(7) := crc_f(f);
    if bad then f(7) := f(7) xor x"5A"; end if;
    return f;
  end function;

  function mk_telem(ch, seq, val : integer) return frame_t is
    variable f : frame_t;
    variable v : std_logic_vector(15 downto 0) := std_logic_vector(to_signed(val, 16));
  begin
    f(0) := SOF_TELEM; f(1) := std_logic_vector(to_unsigned(ch, 8)); f(2) := std_logic_vector(to_unsigned(seq mod 256, 8));
    f(3) := v(15 downto 8); f(4) := v(7 downto 0); f(5) := x"01"; f(6) := x"00";
    f(7) := crc_f(f);
    return f;
  end function;
begin
  clk <= not clk after CLK_P / 2;

  dut : entity work.astra_muscle
    generic map (CLKS_PER_BIT => CPB, TIMEOUT_CLKS => T_OUT, HOLD_CLKS => HOLD, STATUS_PERIOD_CLKS => ST_PER,
                 AGREE_WINDOW_CLKS => 50_000, STUCK_N => 8)
    port map (clk => clk, rst => rst, brain_rx => brain_rx, telem_rx => telem_rx,
              brain_tx => brain_tx, rail_mask => rail_mask, state => state);

  s_rx : entity work.uart_rx generic map (CLKS_PER_BIT => CPB)
    port map (clk => clk, rst => rst, rx => brain_tx, data => s_data, valid => s_valid, frame_err => s_ferr);
  s_par : entity work.frame_parser generic map (SOF => SOF_STATUS)
    port map (clk => clk, rst => rst, byte_in => s_data, byte_valid => s_valid, ok => s_ok, payload => s_payload, crc_err => s_crc);

  process (clk) begin
    if rising_edge(clk) then
      if s_ok = '1' then last_status <= s_payload; n_status <= n_status + 1; end if;
      if watch and rail_mask /= "0111" then bad_rail <= true; end if;
    end if;
  end process;

  -- event log for the plots: time in ns, signal, value
  logger : process
    file f : text open write_mode is "sim/events.csv";
    variable l : line;
    procedure put(name, val : string) is
    begin
      write(l, integer(now / 1 ns)); write(l, string'(",")); write(l, name); write(l, string'(","));
      write(l, val); writeline(f, l);
    end procedure;
  begin
    write(l, string'("t_ns,signal,value")); writeline(f, l);
    loop
      wait on brain_rx, telem_rx, rail_mask, state, scenario, t_stop;
      if brain_rx'event then put("brain_rx", std_logic'image(brain_rx)); end if;
      if telem_rx'event then put("telem_rx", std_logic'image(telem_rx)); end if;
      if rail_mask'event then put("rail_mask", to_string(rail_mask)); end if;
      if state'event then put("state", state_t'image(state)); end if;
      if scenario'event then put("scenario", string'("") & scenario); end if;
      if t_stop'event then put("t_stop", integer'image(integer(t_stop / 1 ns))); end if;
    end loop;
  end process;

  process (rail_mask) begin
    t_rail <= now; n_rail <= n_rail + 1;
  end process;

  process (state) begin
    if n_st < 63 then st_log(n_st) <= state; n_st <= n_st + 1; end if;
  end process;

  stim : process
    variable bseq, tseq : natural := 0;
    variable before : natural;
    variable lat : integer;

    procedure idle(n : natural) is begin wait for n * CLK_P; end procedure;

    procedure send_two(signal l1, l2 : out std_logic; f1, f2 : frame_t) is
    begin
      for i in 0 to 7 loop
        l1 <= '0'; l2 <= '0'; wait for CPB * CLK_P;
        for k in 0 to 7 loop l1 <= f1(i)(k); l2 <= f2(i)(k); wait for CPB * CLK_P; end loop;
        if i = 7 then t_stop <= now; end if;
        l1 <= '1'; l2 <= '1'; wait for CPB * CLK_P;
      end loop;
    end procedure;

    procedure send_brain(f : frame_t) is
    begin send_two(brain_rx, telem_rx, f, (x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00")); end procedure;
    -- telemetry-only frames use a dummy brain frame of zeros: no SOF, the parser ignores it
    procedure hb is begin bseq := bseq + 1; send_brain(mk_assess(bseq, 0, 0, 0, 0, 2)); idle(GAP); end procedure;
    procedure assess(sev, rsk : natural) is begin bseq := bseq + 1; send_brain(mk_assess(bseq, sev, 3, rsk, 1)); idle(GAP); end procedure;
    procedure beat_and_telem(ch, val : integer) is
    begin
      bseq := bseq + 1; tseq := tseq + 1;
      send_two(brain_rx, telem_rx, mk_assess(bseq, 0, 0, 0, 0, 2), mk_telem(ch, tseq, val)); idle(GAP);
    end procedure;
    procedure beats(n : natural) is begin for i in 1 to n loop hb; end loop; end procedure;
  begin
    rst <= '1'; idle(10); rst <= '0'; idle(10);

    scenario <= 'a';
    -- (a) healthy: heartbeats plus in-range telemetry, rails never leave "0111"
    hb; watch <= true;
    for i in 0 to 5 loop beat_and_telem(0, 100 + 10 * i); end loop;
    watch <= false;
    assert not bad_rail report "(a) rails changed during healthy operation" severity failure;
    assert state = NORMAL and rail_mask = "0111" report "(a) not NORMAL" severity failure;

    scenario <= 'b';
    -- (b) model alert, severity 10, risk 200: BACKUP, measured reaction time
    before := n_rail; assess(10, 200);
    assert rail_mask = "1011" and state = BACKUP report "(b) expected BACKUP rails 1011" severity failure;
    assert n_rail = before + 1 report "(b) rails must change exactly once" severity failure;
    lat := (t_rail - (t_stop + (CPB / 2) * CLK_P)) / CLK_P;
    report "LATENCY_CLKS=" & integer'image(lat) & "  (from the middle of the stop bit of the last frame byte to the rail change)";
    assert lat >= 0 and lat <= 20 report "(b) reaction latency out of budget: " & integer'image(lat) severity failure;
    idle(25_000);
    assert last_status(31 downto 24) = x"03" and last_status(23 downto 16) = x"0B"
      report "(b) STATUS frame must report BACKUP and rails 0B" severity failure;
    beats(14);                                            -- brain alive while the hold steps the state down
    assert state = NORMAL and rail_mask = "0111" report "(b) did not return to NORMAL" severity failure;

    scenario <= 'c';
    -- (c) guard only: telemetry above the limit with a small step isolates, no model involved
    beat_and_telem(0, 980); beat_and_telem(0, 990); beat_and_telem(0, 1000);
    before := n_rail; beat_and_telem(0, 1020);
    assert rail_mask = "0011" and state = ISOLATE report "(c) expected ISOLATE rails 0011" severity failure;
    beat_and_telem(0, 1000);
    beats(14);
    assert state = NORMAL report "(c) did not return to NORMAL" severity failure;

    scenario <= 'd';
    -- (d) brain goes silent: SAFE after the timeout; one frame is not enough, three are
    idle(T_OUT + 30_000);
    assert rail_mask = "0000" and state = SAFE report "(d) silent brain must force SAFE" severity failure;
    idle(ST_PER + 20_000);
    assert last_status(31 downto 24) = x"04" and last_status(9) = '1' report "(d) STATUS must show SAFE and the silent flag" severity failure;
    hb; assert state = SAFE report "(d) one frame left SAFE" severity failure;
    hb; assert state = SAFE report "(d) two frames left SAFE" severity failure;
    hb; assert rail_mask = "0111" report "(d) three frames must leave SAFE" severity failure;
    beats(14);
    assert state = NORMAL report "(d) did not settle to NORMAL" severity failure;

    scenario <= 'e';
    -- (e) corrupt CRC: nothing happens, and STATUS reports the error
    before := n_rail;
    bseq := bseq + 1; send_brain(mk_assess(bseq, 14, 3, 255, 1, 1, true)); idle(GAP);
    assert n_rail = before and state = NORMAL report "(e) corrupt frame must not act" severity failure;
    beats(3); idle(ST_PER);
    assert last_status(10) = '1' and unsigned(last_status(7 downto 0)) >= 1
      report "(e) STATUS must show crc flag and error count" severity failure;

    scenario <= 'f';
    -- (f) guard trip (rate break, 8) and model alert (11) in the same clock: one jump to SAFE
    beat_and_telem(1, 0);
    before := n_st;
    bseq := bseq + 1; tseq := tseq + 1;
    send_two(brain_rx, telem_rx, mk_assess(bseq, 11, 3, 200, 1), mk_telem(1, tseq, 100)); idle(GAP);
    assert n_st = before + 1 and st_log(n_st - 1) = SAFE and st_log(n_st - 2) = NORMAL
      report "(f) expected one direct NORMAL -> SAFE change" severity failure;
    assert rail_mask = "0000" report "(f) rails must be off" severity failure;

    report "TB_PASS";
    finish;
    wait;
  end process;
end;
