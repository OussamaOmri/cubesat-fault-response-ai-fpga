library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use work.astra_pkg.all;

-- status_tx -> uart_rx -> frame_parser(5A): checks frame content, timing and the on-change behaviour.
entity tb_status_tx is end;

architecture sim of tb_status_tx is
  constant CLK_P  : time := 10 ns;
  constant CPB    : positive := 16;            -- fast baud for the test, frame is about 1300 clocks
  constant PERIOD : positive := 20000;
  type plog_t is array (0 to 15) of std_logic_vector(47 downto 0);

  signal clk, rst : std_logic := '0';
  signal state : state_t := NORMAL;
  signal rail_mask : std_logic_vector(3 downto 0) := "0111";
  signal seq_echo : std_logic_vector(7 downto 0) := x"00";
  signal guard_tripped, silent, crc_error_seen, state_changed : std_logic := '0';
  signal err_count : std_logic_vector(7 downto 0) := x"00";
  signal tx : std_logic;
  signal rx_data : std_logic_vector(7 downto 0);
  signal rx_valid, rx_ferr : std_logic;
  signal ok, crc_err : std_logic;
  signal payload : std_logic_vector(47 downto 0);
  signal n_ok, n_crc : natural := 0;
  signal plog : plog_t := (others => (others => '0'));
begin
  clk <= not clk after CLK_P / 2;

  dut : entity work.status_tx
    generic map (CLKS_PER_BIT => CPB, PERIOD_CLKS => PERIOD)
    port map (clk => clk, rst => rst, state => state, rail_mask => rail_mask, seq_echo => seq_echo,
              guard_tripped => guard_tripped, silent => silent, crc_error_seen => crc_error_seen,
              err_count => err_count, state_changed => state_changed, tx => tx);
  rx_i : entity work.uart_rx generic map (CLKS_PER_BIT => CPB)
    port map (clk => clk, rst => rst, rx => tx, data => rx_data, valid => rx_valid, frame_err => rx_ferr);
  par : entity work.frame_parser generic map (SOF => SOF_STATUS)
    port map (clk => clk, rst => rst, byte_in => rx_data, byte_valid => rx_valid, ok => ok, payload => payload, crc_err => crc_err);

  monitor : process (clk)
  begin
    if rising_edge(clk) then
      if ok = '1' then plog(n_ok) <= payload; n_ok <= n_ok + 1; end if;
      if crc_err = '1' or rx_ferr = '1' then n_crc <= n_crc + 1; end if;
    end if;
  end process;

  stim : process
    procedure change_pulse is begin state_changed <= '1'; wait for CLK_P; state_changed <= '0'; end procedure;
    procedure idle(n : natural) is begin wait for n * CLK_P; end procedure;
  begin
    rst <= '1'; idle(10); rst <= '0';

    -- 1. periodic frame with the idle inputs
    wait until n_ok = 1 for 30000 * CLK_P;
    assert n_ok = 1 report "no periodic frame" severity failure;
    assert plog(0) = x"18" & x"00" & x"00" & x"07" & x"00" & x"00" report "idle frame content" severity failure;

    -- 2. content follows the inputs
    state <= BACKUP; rail_mask <= "1011"; seq_echo <= x"2A";
    guard_tripped <= '1'; err_count <= x"05";
    wait until n_ok = 2 for 30000 * CLK_P;
    assert n_ok = 2 report "second periodic frame missing" severity failure;
    assert plog(1) = x"18" & x"2A" & x"03" & x"0B" & x"01" & x"05" report "frame content with inputs (guard flag only)" severity failure;

    -- 3. state_changed gives a frame well before the next period
    idle(100); change_pulse;
    wait until n_ok = 3 for 3000 * CLK_P;
    assert n_ok = 3 report "no frame after state_changed" severity failure;

    -- 4. two changes more than a frame apart give two frames
    idle(2000); change_pulse; idle(1600); change_pulse;
    wait until n_ok = 5 for 4000 * CLK_P;
    assert n_ok = 5 report "two separated changes must give two frames" severity failure;

    -- 5. each flag alone lands on its own bit: silent = bit 1, crc seen = bit 2
    guard_tripped <= '0'; silent <= '1'; idle(100); change_pulse;
    wait until n_ok = 6 for 3000 * CLK_P;
    assert plog(5)(15 downto 8) = x"02" report "flags: silent only must be 02" severity failure;
    silent <= '0'; crc_error_seen <= '1'; idle(100); change_pulse;
    wait until n_ok = 7 for 3000 * CLK_P;
    assert plog(6)(15 downto 8) = x"04" report "flags: crc seen only must be 04" severity failure;

    -- 6. a change during a transmission is sent right after, with the new state
    wait until tx = '0' for 30000 * CLK_P;                 -- start of the next periodic frame
    idle(300);
    state <= ISOLATE; rail_mask <= "0011"; change_pulse;
    wait until n_ok = 9 for 6000 * CLK_P;
    assert n_ok = 9 report "change during transmission: expected a follow-up frame" severity failure;
    assert plog(7)(31 downto 24) = x"03" report "in-flight frame must keep its snapshot (BACKUP)" severity failure;
    assert plog(8)(31 downto 24) = x"02" and plog(8)(23 downto 16) = x"03"
      report "follow-up frame must show ISOLATE" severity failure;

    assert n_crc = 0 report "receiver saw crc or framing errors" severity failure;
    report "TB_PASS";
    finish;
    wait;
  end process;
end;
