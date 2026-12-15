library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.astra_pkg.all;

entity tb_crc8 is end;

architecture sim of tb_crc8 is
begin
  process
    constant msg : string := "123456789";
    variable c : std_logic_vector(7 downto 0) := x"00";
  begin
    for i in msg'range loop
      c := crc8_update(c, std_logic_vector(to_unsigned(character'pos(msg(i)), 8)));
    end loop;
    assert c = x"F4" report "crc of 123456789 must be F4" severity failure;

    assert crc8_update(x"00", x"00") = x"00" report "crc of single zero byte" severity failure;

    c := x"00";
    for i in 1 to 6 loop
      c := crc8_update(c, std_logic_vector(to_unsigned(i, 8)));
    end loop;
    assert crc8_update(c, c) = x"00" report "residue after appending crc must be 0" severity failure;

    report "TB_PASS";
    wait;
  end process;
end;
