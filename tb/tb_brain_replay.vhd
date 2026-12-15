library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
use std.textio.all;
use work.astra_pkg.all;

-- Replays sim/replay_frames.hex (one ASSESS frame per 21,000-clock slot, real 921600 baud timing) into astra_muscle.
-- Writes sim/replay_result.csv: slot, highest state level reached in the slot (0 NORMAL .. 4 SAFE), CRC error count
-- from the last STATUS frame. Short hold time so every slot is independent.
entity tb_brain_replay is end;

architecture sim of tb_brain_replay is
  constant CLK_P : time := 10 ns;
  constant CPB   : positive := 109;
  constant SLOT  : natural := 21_000;

  signal clk : std_logic := '0';
  signal rst : std_logic := '0';
  signal brain_rx, telem_rx : std_logic := '1';
  signal brain_tx : std_logic;
  signal rail_mask : std_logic_vector(3 downto 0);
  signal state : state_t;

  signal new_slot : std_logic := '0';
  signal max_lvl : natural := 0;

  signal s_data : std_logic_vector(7 downto 0);
  signal s_valid, s_ferr, s_ok, s_crc : std_logic;
  signal s_payload : std_logic_vector(47 downto 0);
  signal err_cnt : natural := 0;
  signal idx_s : natural := 0;
begin
  clk <= not clk after CLK_P / 2;

  dut : entity work.astra_muscle
    generic map (CLKS_PER_BIT => CPB, TIMEOUT_CLKS => 200_000, HOLD_CLKS => 2000,
                 STATUS_PERIOD_CLKS => 50_000, AGREE_WINDOW_CLKS => 5000)
    port map (clk => clk, rst => rst, brain_rx => brain_rx, telem_rx => telem_rx, brain_tx => brain_tx,
              rail_mask => rail_mask, state => state);

  s_rx : entity work.uart_rx generic map (CLKS_PER_BIT => CPB)
    port map (clk => clk, rst => rst, rx => brain_tx, data => s_data, valid => s_valid, frame_err => s_ferr);
  s_par : entity work.frame_parser generic map (SOF => SOF_STATUS, IDLE_TIMEOUT_CLKS => 37 * CPB)
    port map (clk => clk, rst => rst, byte_in => s_data, byte_valid => s_valid, ok => s_ok, payload => s_payload,
              crc_err => s_crc);

  track : process (clk)
    variable m : natural := 0;
    variable cnt : natural := 0;
    variable prev_st : state_t := NORMAL;
    variable prev_rl : std_logic_vector(3 downto 0) := "0111";
    variable first : boolean := true;
    file ftr : text open write_mode is "sim/replay_trace.csv";
    file fst : text open write_mode is "sim/replay_status.csv";
    variable o : line;
  begin
    if rising_edge(clk) then
      if first then
        write(o, string'("slot,clk_in_slot,level,rails")); writeline(ftr, o);
        write(o, string'("slot,payload")); writeline(fst, o); first := false;
      end if;
      if s_ok = '1' then
        err_cnt <= to_integer(unsigned(s_payload(7 downto 0)));
        write(o, idx_s); write(o, string'(",")); hwrite(o, s_payload); writeline(fst, o);
      end if;
      if new_slot = '1' then m := state_t'pos(state); cnt := 0; else m := maximum(m, state_t'pos(state)); cnt := cnt + 1; end if;
      max_lvl <= m;
      if state /= prev_st or rail_mask /= prev_rl then
        write(o, idx_s); write(o, string'(",")); write(o, cnt); write(o, string'(",")); write(o, state_t'pos(state));
        write(o, string'(",")); write(o, to_integer(unsigned(rail_mask))); writeline(ftr, o);
        prev_st := state; prev_rl := rail_mask;
      end if;
    end if;
  end process;

  stim : process
    file fin : text;
    file fout : text;
    variable st : file_open_status;
    variable l, o : line;
    variable f : std_logic_vector(63 downto 0);
    variable idx : natural := 0;

    procedure tx_byte(b : std_logic_vector(7 downto 0)) is
    begin
      brain_rx <= '0'; wait for CPB * CLK_P;
      for i in 0 to 7 loop brain_rx <= b(i); wait for CPB * CLK_P; end loop;
      brain_rx <= '1'; wait for CPB * CLK_P;
    end procedure;
  begin
    file_open(st, fout, "sim/replay_result.csv", write_mode);
    assert st = open_ok report "cannot open replay_result.csv" severity failure;
    write(o, string'("slot,max_level,err_count")); writeline(fout, o);
    file_open(st, fin, "sim/replay_frames.hex", read_mode);
    assert st = open_ok report "cannot open replay_frames.hex" severity failure;

    rst <= '1'; wait for 5 * CLK_P; rst <= '0'; wait for 5 * CLK_P;
    while not endfile(fin) loop
      readline(fin, l);
      if l'length >= 16 then
        hread(l, f);
        idx_s <= idx; new_slot <= '1'; wait for CLK_P; new_slot <= '0';
        for i in 7 downto 0 loop tx_byte(f(8 * i + 7 downto 8 * i)); end loop;
        wait for (SLOT - 8 * 10 * CPB - 1) * CLK_P;
        write(o, idx); write(o, string'(",")); write(o, max_lvl); write(o, string'(",")); write(o, err_cnt);
        writeline(fout, o);
        idx := idx + 1;
      end if;
    end loop;
    file_close(fin); file_close(fout);
    report "TB_PASS";
    finish;
    wait;
  end process;
end;
