--------------------------------------------------------------------------------
-- File    : prbs_ss_scrambler.vhd
-- Mo ta   : Multiplicative (self-synchronizing) scrambler / descrambler.
--           Dung de SO SANH voi additive scrambler trong bao cao.
--
--   Scrambler   : y(n) = x(n) xor y(n-G_TAP) xor y(n-G_N)  (hoi tiep tu ngo ra)
--   Descrambler : x(n) = y(n) xor y(n-G_TAP) xor y(n-G_N)  (feed-forward tu ngo vao)
--
--   Uu diem  : RX tu dong bo sau G_N bit, khong can xung dong bo khung.
--   Nhuoc diem: 1 loi tren kenh -> 3 loi sau giai xao tron (vi tri n, n+G_TAP,
--               n+G_N) - "error multiplication". Neu thanh ghi = 0 va du lieu
--               toan 0 thi ngo ra cung toan 0.
--   Vi du thuc te: 10GBASE-R 64b/66b dung 1 + x^39 + x^58 kieu nay.
-- Do tre : 1 chu ky clock; vout bao dout hop le (noi vao ce cua tang sau).
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity prbs_ss_scrambler is
    generic (
        G_N          : positive := 7;
        G_TAP        : positive := 6;
        G_DESCRAMBLE : boolean  := false   -- false: scrambler, true: descrambler
    );
    port (
        clk  : in  std_logic;
        rst  : in  std_logic;
        ce   : in  std_logic;
        din  : in  std_logic;
        dout : out std_logic;
        vout : out std_logic   -- dout hop le (xung 1 clk)
    );
end prbs_ss_scrambler;

architecture rtl of prbs_ss_scrambler is
    signal hist   : std_logic_vector(G_N downto 1) := (others => '1');
    signal dout_r : std_logic := '0';
    signal vout_r : std_logic := '0';
    signal o      : std_logic;
begin
    assert (G_TAP >= 1) and (G_TAP < G_N)
        report "prbs_ss_scrambler: G_TAP phai nam trong [1, G_N-1]" severity failure;

    o <= din xor hist(G_TAP) xor hist(G_N);

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                hist   <= (others => '1');
                dout_r <= '0';
                vout_r <= '0';
            else
                vout_r <= ce;
                if ce = '1' then
                    dout_r <= o;
                    if G_DESCRAMBLE then
                        hist <= hist(G_N-1 downto 1) & din;  -- nho bit NHAN DUOC
                    else
                        hist <= hist(G_N-1 downto 1) & o;    -- nho bit DA PHAT
                    end if;
                end if;
            end if;
        end if;
    end process;

    dout <= dout_r;
    vout <= vout_r;
end rtl;
