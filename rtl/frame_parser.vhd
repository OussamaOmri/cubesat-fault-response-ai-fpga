library ieee;
use ieee.std_logic_1164.all;
use work.astra_pkg.all;

-- Hunts for SOF, collects 6 payload bytes and a CRC byte. ok / crc_err are one-clock pulses.
-- A partial frame is dropped after IDLE_TIMEOUT_CLKS without a byte, so a false SOF
-- or a truncated frame does not swallow the next frame that follows after a gap.
-- Limit: a false SOF immediately followed by a good frame (no gap) costs that one frame.
entity frame_parser is
  generic (
    SOF               : std_logic_vector(7 downto 0);
    IDLE_TIMEOUT_CLKS : positive := 4000      -- about 3.7 byte times at 921600 baud, 100 MHz
  );
  port (
    clk, rst   : in  std_logic;
    byte_in    : in  std_logic_vector(7 downto 0);
    byte_valid : in  std_logic;
    ok         : out std_logic;
    payload    : out std_logic_vector(47 downto 0);   -- byte 1 in 47..40, byte 6 in 7..0
    crc_err    : out std_logic
  );
end;

architecture rtl of frame_parser is
  type st_t is (HUNT, COLLECT);
  signal st   : st_t := HUNT;
  signal n    : natural range 0 to 6 := 0;
  signal crc  : std_logic_vector(7 downto 0) := x"00";
  signal sh   : std_logic_vector(47 downto 0) := (others => '0');
  signal idle : natural range 0 to IDLE_TIMEOUT_CLKS := 0;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      ok <= '0';
      crc_err <= '0';
      if rst = '1' then
        st <= HUNT; n <= 0; idle <= 0;
      elsif byte_valid = '1' then
        idle <= 0;
        case st is
          when HUNT =>
            if byte_in = SOF then st <= COLLECT; n <= 0; crc <= x"00"; end if;
          when COLLECT =>
            if n < 6 then
              sh  <= sh(39 downto 0) & byte_in;
              crc <= crc8_update(crc, byte_in);
              n   <= n + 1;
            else                                   -- seventh byte is the CRC
              if byte_in = crc then ok <= '1'; payload <= sh; else crc_err <= '1'; end if;
              st <= HUNT;
            end if;
        end case;
      elsif st = COLLECT then
        if idle = IDLE_TIMEOUT_CLKS then st <= HUNT; else idle <= idle + 1; end if;
      end if;
    end if;
  end process;
end;
