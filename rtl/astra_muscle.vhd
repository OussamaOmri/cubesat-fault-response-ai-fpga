library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.astra_pkg.all;

-- FPGA muscle. brain_rx: ASSESS/HEARTBEAT frames from the brain board. telem_rx: TELEM frames.
-- brain_tx: STATUS frames back to the brain. rail_mask: bit0 payload, bit1 comms, bit2 aux, bit3 backup enable.
entity astra_muscle is
  generic (
    CLKS_PER_BIT       : positive := 109;           -- 921600 baud at 100 MHz
    TIMEOUT_CLKS       : positive := 50_000_000;    -- brain silent after 500 ms
    HOLD_CLKS          : positive := 5_000_000;     -- 50 ms per step-down
    STATUS_PERIOD_CLKS : positive := 10_000_000;    -- 100 ms
    AGREE_WINDOW_CLKS  : positive := 500_000_000;   -- 5 s
    RISK_THRESHOLD     : natural  := 128;
    STUCK_N            : positive := 8
  );
  port (
    clk, rst  : in  std_logic;
    brain_rx  : in  std_logic;
    telem_rx  : in  std_logic;
    brain_tx  : out std_logic;
    rail_mask : out std_logic_vector(3 downto 0);
    state     : out state_t
  );
end;

architecture rtl of astra_muscle is
  signal b_data, t_data : std_logic_vector(7 downto 0);
  signal b_valid, b_ferr, t_valid, t_ferr : std_logic;
  signal b_ok, t_ok, b_crc, t_crc : std_logic;
  signal b_pl, t_pl : std_logic_vector(47 downto 0);

  signal alive, assess_valid : std_logic;
  signal a_subsys, a_sev : std_logic_vector(3 downto 0);
  signal a_class, a_risk, a_hor, a_seq, a_gap : std_logic_vector(7 downto 0);

  signal g_trip : std_logic;
  signal g_sev  : std_logic_vector(3 downto 0);
  signal g_ch   : std_logic_vector(7 downto 0);

  signal tgt_valid : std_logic;
  signal tgt_sev   : std_logic_vector(3 downto 0);
  signal silent, changed : std_logic;
  signal state_i : state_t;
  signal rails_i : std_logic_vector(3 downto 0);

  signal guard_flag, crc_seen : std_logic := '0';
  signal err_cnt : unsigned(7 downto 0) := (others => '0');
begin
  state <= state_i;
  rail_mask <= rails_i;

  -- brain link
  b_rx : entity work.uart_rx generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, rx => brain_rx, data => b_data, valid => b_valid, frame_err => b_ferr);
  b_par : entity work.frame_parser generic map (SOF => SOF_ASSESS, IDLE_TIMEOUT_CLKS => 37 * CLKS_PER_BIT)
    port map (clk => clk, rst => rst, byte_in => b_data, byte_valid => b_valid, ok => b_ok, payload => b_pl, crc_err => b_crc);
  b_if : entity work.brain_if
    port map (clk => clk, rst => rst, frame_ok => b_ok, payload => b_pl, alive => alive, assess_valid => assess_valid,
              subsys => a_subsys, sev => a_sev, class_id => a_class, risk => a_risk, horizon => a_hor,
              seq_echo => a_seq, seq_gap => a_gap);

  -- telemetry link
  t_rx : entity work.uart_rx generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, rx => telem_rx, data => t_data, valid => t_valid, frame_err => t_ferr);
  t_par : entity work.frame_parser generic map (SOF => SOF_TELEM, IDLE_TIMEOUT_CLKS => 37 * CLKS_PER_BIT)
    port map (clk => clk, rst => rst, byte_in => t_data, byte_valid => t_valid, ok => t_ok, payload => t_pl, crc_err => t_crc);
  guard : entity work.reflex_guard generic map (STUCK_N => STUCK_N)
    port map (clk => clk, rst => rst, tel_ok => t_ok, tel_ch => t_pl(47 downto 40), tel_val => signed(t_pl(31 downto 16)),
              tel_valid_flag => t_pl(8), trip => g_trip, sev => g_sev, trip_ch => g_ch);

  -- decision
  arb : entity work.arbiter generic map (RISK_THRESHOLD => RISK_THRESHOLD, AGREE_WINDOW_CLKS => AGREE_WINDOW_CLKS)
    port map (clk => clk, rst => rst, guard_trip => g_trip, guard_sev => g_sev, assess_valid => assess_valid,
              assess_sev => a_sev, assess_risk => a_risk, target_valid => tgt_valid, target_sev => tgt_sev);
  wd : entity work.watchdog generic map (TIMEOUT_CLKS => TIMEOUT_CLKS)
    port map (clk => clk, rst => rst, alive => alive, silent => silent);
  fsm : entity work.action_fsm generic map (HOLD_CLKS => HOLD_CLKS)
    port map (clk => clk, rst => rst, target_valid => tgt_valid, target_sev => tgt_sev, silent => silent, alive => alive,
              state => state_i, rail_mask => rails_i, state_changed => changed);

  -- status back to the brain
  stx : entity work.status_tx generic map (CLKS_PER_BIT => CLKS_PER_BIT, PERIOD_CLKS => STATUS_PERIOD_CLKS)
    port map (clk => clk, rst => rst, state => state_i, rail_mask => rails_i, seq_echo => a_seq,
              guard_tripped => guard_flag, silent => silent, crc_error_seen => crc_seen,
              err_count => std_logic_vector(err_cnt), state_changed => changed, tx => brain_tx);

  -- sticky flags for STATUS: guard flag clears when back to NORMAL; crc flag and counter saturate until reset
  process (clk)
    variable bad : boolean;
  begin
    if rising_edge(clk) then
      bad := b_crc = '1' or t_crc = '1' or b_ferr = '1' or t_ferr = '1';
      if rst = '1' then
        guard_flag <= '0'; crc_seen <= '0'; err_cnt <= (others => '0');
      else
        if g_trip = '1' then guard_flag <= '1'; elsif state_i = NORMAL then guard_flag <= '0'; end if;
        if bad then
          crc_seen <= '1';
          if err_cnt /= 255 then err_cnt <= err_cnt + 1; end if;
        end if;
      end if;
    end if;
  end process;
end;
