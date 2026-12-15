library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Decodes ASSESS (type 1) and HEARTBEAT (type 2) frames, version 1 only.
-- Duplicate SEQ is ignored (and does not count as alive); a SEQ jump is accepted and counted.
entity brain_if is
  port (
    clk, rst     : in  std_logic;
    frame_ok     : in  std_logic;
    payload      : in  std_logic_vector(47 downto 0);
    alive        : out std_logic;
    assess_valid : out std_logic;
    subsys       : out std_logic_vector(3 downto 0);
    sev     : out std_logic_vector(3 downto 0);
    class_id     : out std_logic_vector(7 downto 0);
    risk         : out std_logic_vector(7 downto 0);
    horizon      : out std_logic_vector(7 downto 0);
    seq_echo     : out std_logic_vector(7 downto 0);
    seq_gap      : out std_logic_vector(7 downto 0)
  );
end;

architecture rtl of brain_if is
  signal last_seq  : unsigned(7 downto 0) := (others => '0');
  signal seq_known : boolean := false;
  signal gap       : unsigned(7 downto 0) := (others => '0');
begin
  seq_gap <= std_logic_vector(gap);

  process (clk)
    variable ver, typ : std_logic_vector(3 downto 0);
    variable seq      : unsigned(7 downto 0);
  begin
    if rising_edge(clk) then
      alive <= '0';
      assess_valid <= '0';
      if rst = '1' then
        seq_known <= false; gap <= (others => '0');
        subsys <= (others => '0'); sev <= (others => '0'); class_id <= (others => '0');
        risk <= (others => '0'); horizon <= (others => '0'); seq_echo <= (others => '0');
      elsif frame_ok = '1' then
        ver := payload(47 downto 44);
        typ := payload(43 downto 40);
        seq := unsigned(payload(39 downto 32));
        if ver = x"1" and (typ = x"1" or typ = x"2") and not (seq_known and seq = last_seq) then
          if seq_known and seq /= last_seq + 1 and gap /= 255 then gap <= gap + 1; end if;
          last_seq <= seq; seq_known <= true; alive <= '1';
          if typ = x"1" then
            assess_valid <= '1';
            subsys   <= payload(31 downto 28);
            sev <= payload(27 downto 24);
            class_id <= payload(23 downto 16);
            risk     <= payload(15 downto 8);
            horizon  <= payload(7 downto 0);
            seq_echo <= std_logic_vector(seq);
          end if;
        end if;
      end if;
    end if;
  end process;
end;
