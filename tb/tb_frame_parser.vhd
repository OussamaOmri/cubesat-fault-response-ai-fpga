library ieee;
use std.env.finish;
use ieee.std_logic_1164.all;
use work.astra_pkg.all;

entity tb_frame_parser is end;

architecture sim of tb_frame_parser is
  constant CLK_P   : time := 10 ns;
  constant TIMEOUT : positive := 200;   -- parser idle timeout used here (clocks)
  constant GAP     : natural := 10;     -- clocks between bytes inside a frame
  type b6_t is array (1 to 6) of std_logic_vector(7 downto 0);

  signal clk, rst : std_logic := '0';
  signal byte_in  : std_logic_vector(7 downto 0) := (others => '0');
  signal byte_valid : std_logic := '0';
  signal ok, crc_err : std_logic;
  signal payload : std_logic_vector(47 downto 0);
  signal n_ok, n_err : natural := 0;
  signal last_payload : std_logic_vector(47 downto 0) := (others => '0');

  procedure put(signal bi : out std_logic_vector(7 downto 0); signal bv : out std_logic; b : std_logic_vector(7 downto 0)) is
  begin
    bi <= b; bv <= '1'; wait for CLK_P; bv <= '0'; wait for GAP * CLK_P;
  end procedure;

  function crc_of(p : b6_t) return std_logic_vector is
    variable c : std_logic_vector(7 downto 0) := x"00";
  begin
    for i in 1 to 6 loop c := crc8_update(c, p(i)); end loop;
    return c;
  end function;
begin
  clk <= not clk after CLK_P / 2;
  dut : entity work.frame_parser
    generic map (SOF => SOF_ASSESS, IDLE_TIMEOUT_CLKS => TIMEOUT)
    port map (clk => clk, rst => rst, byte_in => byte_in, byte_valid => byte_valid,
              ok => ok, payload => payload, crc_err => crc_err);

  monitor : process (clk)
  begin
    if rising_edge(clk) then
      if ok = '1' then n_ok <= n_ok + 1; last_payload <= payload; end if;
      if crc_err = '1' then n_err <= n_err + 1; end if;
    end if;
  end process;

  stim : process
    constant GOOD : b6_t := (x"11", x"01", x"23", x"02", x"C8", x"03");
    variable bad  : b6_t;
    type b8_t is array (0 to 7) of std_logic_vector(7 downto 0);
    constant C_FRAME : b8_t := (x"A5", x"11", x"01", x"23", x"02", x"C8", x"03", x"BB");
    procedure frame(p : b6_t; corrupt : boolean := false) is
      variable crc : std_logic_vector(7 downto 0) := crc_of(p);
    begin
      put(byte_in, byte_valid, SOF_ASSESS);
      for i in 1 to 6 loop put(byte_in, byte_valid, p(i)); end loop;
      if corrupt then crc := crc xor x"01"; end if;
      put(byte_in, byte_valid, crc);
    end procedure;
    procedure silence is begin wait for (TIMEOUT + 50) * CLK_P; end procedure;
  begin
    rst <= '1'; wait for 5 * CLK_P; rst <= '0'; wait for 5 * CLK_P;

    -- 1. valid frame: one ok, payload bytes 1..6
    frame(GOOD); wait for 5 * CLK_P;
    assert n_ok = 1 and n_err = 0 report "valid frame: counts" severity failure;
    assert last_payload = x"11012302C803" report "valid frame: payload" severity failure;

    -- 2. one flipped bit in the payload: crc_err, no ok
    bad := GOOD; bad(3) := x"A3";
    put(byte_in, byte_valid, SOF_ASSESS);
    for i in 1 to 6 loop put(byte_in, byte_valid, bad(i)); end loop;
    put(byte_in, byte_valid, crc_of(GOOD));     -- crc of the original payload
    wait for 5 * CLK_P;
    assert n_ok = 1 and n_err = 1 report "bad payload: expected crc_err only" severity failure;

    -- 3. garbage (containing a false SOF), then silence, then a valid frame
    put(byte_in, byte_valid, x"00"); put(byte_in, byte_valid, x"FF");
    put(byte_in, byte_valid, SOF_ASSESS); put(byte_in, byte_valid, x"12");
    silence;
    frame(GOOD); wait for 5 * CLK_P;
    assert n_ok = 2 and n_err = 1 report "garbage then silence: frame lost" severity failure;

    -- 4. payload full of SOF bytes decodes
    frame((x"A5", x"A5", x"A5", x"A5", x"A5", x"A5")); wait for 5 * CLK_P;
    assert n_ok = 3 and last_payload = x"A5A5A5A5A5A5" report "SOF inside payload" severity failure;

    -- 5. truncated frame, silence, valid frame: exactly one new ok
    put(byte_in, byte_valid, SOF_ASSESS); put(byte_in, byte_valid, x"11"); put(byte_in, byte_valid, x"01");
    silence;
    frame(GOOD); wait for 5 * CLK_P;
    assert n_ok = 4 and n_err = 1 report "truncated then valid" severity failure;

    -- 6. documented limit: a false SOF directly followed by a valid frame eats that frame,
    --    but no false ok appears and the next frame decodes
    put(byte_in, byte_valid, SOF_ASSESS);
    frame(GOOD); wait for 5 * CLK_P;
    assert n_ok = 4 report "false SOF + frame: unexpected ok" severity failure;
    silence;
    frame(GOOD); wait for 5 * CLK_P;
    assert n_ok = 5 report "recovery after false SOF failed" severity failure;

    -- 7. a different SOF is ignored by this parser
    put(byte_in, byte_valid, SOF_TELEM);
    for i in 1 to 6 loop put(byte_in, byte_valid, GOOD(i)); end loop;
    put(byte_in, byte_valid, crc_of(GOOD));
    wait for 5 * CLK_P;
    assert n_ok = 5 report "foreign SOF accepted" severity failure;

    -- 8. bytes produced by the C encoder (brain/frame.c, literal incl. CRC) are accepted
    for i in 0 to 7 loop put(byte_in, byte_valid, C_FRAME(i)); end loop;
    wait for 5 * CLK_P;
    assert n_ok = 6 and last_payload = x"11012302C803" report "C-encoded frame rejected" severity failure;

    report "TB_PASS";
    finish;
    wait;
  end process;
end;
