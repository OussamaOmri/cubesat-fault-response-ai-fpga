library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.astra_pkg.all;

-- The real default timing of astra_muscle (hold 50 ms per step, brain-silent timeout 500 ms, status every 100 ms), 100 MHz clock.
-- Needs about 100 M clocks: run with --stop-time 2000ms (sim/run.ps1 -Tb defaults -Stop 2000ms).
entity tb_defaults is end;

architecture sim of tb_defaults is
  constant CLK_P : time := 10 ns;
  constant CPB   : positive := 109;
  type frame_t is array (0 to 7) of std_logic_vector(7 downto 0);

  signal clk : std_logic := '0';
  signal rst : std_logic := '0';
  signal brain_rx, telem_rx : std_logic := '1';
  signal brain_tx : std_logic;
  signal rail_mask : std_logic_vector(3 downto 0);
  signal state : state_t;

  signal s_data : std_logic_vector(7 downto 0);
  signal s_valid, s_ferr, s_ok, s_crc : std_logic;
  signal s_payload : std_logic_vector(47 downto 0);
  signal n_status : natural := 0;
  signal last_state, last_rails : std_logic_vector(7 downto 0) := x"FF";

  function mk(typ, seq, sev, rsk : natural) return frame_t is
    variable f : frame_t; variable c : std_logic_vector(7 downto 0) := x"00";
  begin
    f(0) := SOF_ASSESS; f(1) := std_logic_vector(to_unsigned(16 + typ, 8)); f(2) := std_logic_vector(to_unsigned(seq mod 256, 8));
    f(3) := std_logic_vector(to_unsigned(sev, 8)); f(4) := x"FF"; f(5) := std_logic_vector(to_unsigned(rsk, 8)); f(6) := x"FF";
    for i in 1 to 6 loop c := crc8_update(c, f(i)); end loop;
    f(7) := c;
    return f;
  end function;
begin
  clk <= not clk after CLK_P / 2;
  dut : entity work.astra_muscle port map (clk => clk, rst => rst, brain_rx => brain_rx, telem_rx => telem_rx,
                                           brain_tx => brain_tx, rail_mask => rail_mask, state => state);
  s_rx : entity work.uart_rx generic map (CLKS_PER_BIT => CPB)
    port map (clk => clk, rst => rst, rx => brain_tx, data => s_data, valid => s_valid, frame_err => s_ferr);
  s_par : entity work.frame_parser generic map (SOF => SOF_STATUS, IDLE_TIMEOUT_CLKS => 37 * CPB)
    port map (clk => clk, rst => rst, byte_in => s_data, byte_valid => s_valid, ok => s_ok, payload => s_payload, crc_err => s_crc);
  process (clk) begin
    if rising_edge(clk) and s_ok = '1' then
      n_status <= n_status + 1; last_state <= s_payload(31 downto 24); last_rails <= s_payload(23 downto 16);
    end if;
  end process;

  stim : process
    variable seq : natural := 0;
    procedure send(f : frame_t) is
    begin
      for k in 0 to 7 loop
        brain_rx <= '0'; wait for CPB * CLK_P;
        for i in 0 to 7 loop brain_rx <= f(k)(i); wait for CPB * CLK_P; end loop;
        brain_rx <= '1'; wait for CPB * CLK_P;
      end loop;
    end procedure;
    procedure beat is begin seq := seq + 1; send(mk(2, seq, 0, 0)); end procedure;
    procedure chk(s : state_t; r : std_logic_vector(3 downto 0); msg : string) is
    begin
      assert state = s report msg & ": state " & state_t'image(state) & ", wanted " & state_t'image(s) severity failure;
      assert rail_mask = r report msg & ": rails" severity failure;
    end procedure;
  begin
    rst <= '1'; wait for 5 * CLK_P; rst <= '0'; wait for 5 * CLK_P;
    -- alive, then a model alarm (severity 9, risk 200)
    beat; wait for 1 ms; beat;
    chk(NORMAL, "0111", "after heartbeats");
    seq := seq + 1; send(mk(1, seq, 9, 200)); wait for 2 us;
    chk(BACKUP, "1011", "alarm");
    -- keep the brain alive and watch the real 50 ms step-downs
    wait for 40 ms; beat; chk(BACKUP, "1011", "t+40ms");
    wait for 20 ms; chk(ISOLATE, "0011", "t+60ms");
    wait for 45 ms; beat; chk(WATCH, "0111", "t+105ms");
    wait for 50 ms; beat; chk(NORMAL, "0111", "t+155ms");
    -- brain goes silent: 500 ms timeout from the last frame
    wait for 480 ms; chk(NORMAL, "0111", "silent 480 ms");
    wait for 40 ms; chk(SAFE, "0000", "silent 520 ms");
    -- recovery: three heartbeats lead out of SAFE to WATCH
    wait for 60 ms; beat; wait for 1 ms; beat; wait for 1 ms; beat; wait for 1 ms;
    assert state /= SAFE report "still SAFE after three heartbeats" severity failure;
    -- STATUS frames kept coming every 100 ms and the last one tells the truth
    wait for 150 ms;
    assert n_status >= 8 report "too few STATUS frames: " & integer'image(n_status) severity failure;
    assert last_state = std_logic_vector(to_unsigned(state_t'pos(state), 8)) report "STATUS state differs from the real state" severity failure;
    report "TB_PASS";
    finish;
    wait;
  end process;
end;
