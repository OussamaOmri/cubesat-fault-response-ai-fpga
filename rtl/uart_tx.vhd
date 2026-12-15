library ieee;
use ieee.std_logic_1164.all;

-- 8N1 transmitter. Pulse start for one clock while busy = '0'. busy is high for exactly 10 bit times.
entity uart_tx is
  generic (CLKS_PER_BIT : positive := 109);
  port (
    clk, rst : in  std_logic;
    data     : in  std_logic_vector(7 downto 0);
    start    : in  std_logic;
    tx       : out std_logic;
    busy     : out std_logic
  );
end;

architecture rtl of uart_tx is
  type st_t is (IDLE, SEND);
  signal st  : st_t := IDLE;
  signal cnt : natural range 0 to CLKS_PER_BIT - 1 := 0;
  signal idx : natural range 0 to 9 := 0;       -- 0 start bit, 1..8 data bits, 9 stop bit
  signal sh  : std_logic_vector(7 downto 0) := (others => '0');
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        st <= IDLE; tx <= '1'; busy <= '0'; cnt <= 0; idx <= 0;
      else
        case st is
          when IDLE =>
            tx <= '1';
            if start = '1' then
              sh <= data; busy <= '1'; tx <= '0'; idx <= 0; cnt <= 0; st <= SEND;
            end if;
          when SEND =>
            if cnt = CLKS_PER_BIT - 1 then
              cnt <= 0;
              if idx = 9 then
                busy <= '0'; st <= IDLE;
              else
                idx <= idx + 1;
                if idx < 8 then tx <= sh(idx); else tx <= '1'; end if;
              end if;
            else
              cnt <= cnt + 1;
            end if;
        end case;
      end if;
    end if;
  end process;
end;
