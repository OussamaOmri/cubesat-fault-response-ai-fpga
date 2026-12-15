library ieee;
use ieee.std_logic_1164.all;
use work.astra_pkg.all;

-- Sends one 8-byte STATUS frame every PERIOD_CLKS (counted from the previous frame) and once more
-- after any state_changed. The inputs are copied when a frame starts, so a frame is always consistent;
-- a change during a transmission is sent in a follow-up frame.
entity status_tx is
  generic (CLKS_PER_BIT : positive := 109; PERIOD_CLKS : positive := 10_000_000);   -- 100 ms at 100 MHz
  port (
    clk, rst       : in  std_logic;
    state          : in  state_t;
    rail_mask      : in  std_logic_vector(3 downto 0);
    seq_echo       : in  std_logic_vector(7 downto 0);
    guard_tripped  : in  std_logic;
    silent         : in  std_logic;
    crc_error_seen : in  std_logic;
    err_count      : in  std_logic_vector(7 downto 0);
    state_changed  : in  std_logic;
    tx             : out std_logic
  );
end;

architecture rtl of status_tx is
  type st_t is (IDLE, S_START, S_BUSY0, S_BUSY1, S_BUSY2);
  type frame_t is array (0 to 7) of std_logic_vector(7 downto 0);
  signal st      : st_t := IDLE;
  signal frame   : frame_t := (others => (others => '0'));
  signal idx     : natural range 0 to 7 := 0;
  signal cnt     : natural range 0 to PERIOD_CLKS := 0;
  signal pending : std_logic := '0';
  signal tx_data : std_logic_vector(7 downto 0) := (others => '0');
  signal tx_start, tx_busy : std_logic := '0';
begin
  u_tx : entity work.uart_tx
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, data => tx_data, start => tx_start, tx => tx, busy => tx_busy);

  process (clk)
    variable f : frame_t;
    variable c : std_logic_vector(7 downto 0);
  begin
    if rising_edge(clk) then
      tx_start <= '0';
      if state_changed = '1' then pending <= '1'; end if;
      if cnt < PERIOD_CLKS then cnt <= cnt + 1; end if;
      if rst = '1' then
        st <= IDLE; pending <= '0'; cnt <= 0;
      else
        case st is
          when IDLE =>
            if pending = '1' or cnt = PERIOD_CLKS then
              f(0) := SOF_STATUS;
              f(1) := x"18";                                     -- version 1, type 8
              f(2) := seq_echo;
              f(3) := state_code(state);
              f(4) := x"0" & rail_mask;
              f(5) := "00000" & crc_error_seen & silent & guard_tripped;
              f(6) := err_count;
              c := x"00";
              for i in 1 to 6 loop c := crc8_update(c, f(i)); end loop;
              f(7) := c;
              frame <= f; idx <= 0; cnt <= 0;
              if state_changed = '0' then pending <= '0'; end if;
              st <= S_START;
            end if;
          when S_START =>
            tx_data <= frame(idx); tx_start <= '1'; st <= S_BUSY0;
          when S_BUSY0 =>
            st <= S_BUSY1;
          when S_BUSY1 =>
            if tx_busy = '1' then st <= S_BUSY2; end if;
          when S_BUSY2 =>
            if tx_busy = '0' then
              if idx = 7 then st <= IDLE; else idx <= idx + 1; st <= S_START; end if;
            end if;
        end case;
      end if;
    end if;
  end process;
end;
