--------------------------------------------------------------------------------
-- File    : prbs_add_scrambler.vhd
-- Mo ta   : Additive (frame-synchronous) scrambler / descrambler, tong quat.
--           Cung MOT entity dung cho ca TX va RX (phep XOR la tu nghich dao).
--
-- Da thuc : G(x) = 1 + x^G_TAP + x^G_N   (quy uoc vi tri tap nhu ITU-T/IEEE)
--           st(k) = bit da tre k chu ky; feedback = st(G_N) xor st(G_TAP);
--           bit PRBS lay tai tang x^G_N (st(G_N)).
--           Mac dinh G_N=7, G_TAP=6 -> trung chuoi SONET/SDH (G.707):
--           seed 1111111 -> byte dau FE 04 18 51 E4 59 D4 FA ...
--           Mot so cau hinh khac:  PRBS9 (9,5), PRBS15 (15,14),
--           PRBS23 (23,18), PRBS31 (31,28), IEEE 802.11 (7,4).
--
-- Song song: G_W bit / chu ky clock. din(G_W-1) la bit DEN TRUOC (MSB first).
--           Throughput = G_W x f_clk. G_W = 1 la ban noi tiep.
--
-- Cong   : ce   - clock enable (cho phep chay cham de demo tren LED)
--          load - nap lai seed (mo phong xung dong bo khung); trong chu ky
--                 load du lieu di qua KHONG xao tron (giong byte A1/A2 cua
--                 SONET khong bi xao tron).
-- Do tre : 1 chu ky clock; vout/lout di kem dout de RX biet bit nao hop le
--          va bit nao la dong bo khung (thay cho reset chung giua TX va RX).
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity prbs_add_scrambler is
    generic (
        G_N    : positive := 7;                    -- bac da thuc
        G_TAP  : positive := 6;                    -- tap thu hai (1 <= G_TAP < G_N)
        G_W    : positive := 1;                    -- so bit xu ly moi chu ky
        G_SEED : std_logic_vector(30 downto 0) := (others => '1')  -- dung G_N bit thap
    );
    port (
        clk  : in  std_logic;
        rst  : in  std_logic;                      -- reset dong bo, muc cao
        ce   : in  std_logic;
        load : in  std_logic;
        din  : in  std_logic_vector(G_W-1 downto 0);
        dout : out std_logic_vector(G_W-1 downto 0);
        vout : out std_logic;                      -- dout hop le (xung 1 clk) -> noi vao ce cua RX
        lout : out std_logic;                      -- dout la bit dong bo khung -> noi vao load cua RX
        prbs : out std_logic_vector(G_W-1 downto 0) -- chuoi PRBS dung cho debug/ILA
    );
end prbs_add_scrambler;

architecture rtl of prbs_add_scrambler is
    function seed_vec return std_logic_vector is
        variable v : std_logic_vector(G_N downto 1);
    begin
        for k in 1 to G_N loop
            v(k) := G_SEED(k-1);
        end loop;
        return v;
    end function;

    constant C_SEED : std_logic_vector(G_N downto 1) := seed_vec;

    signal st     : std_logic_vector(G_N downto 1) := C_SEED;
    signal dout_r : std_logic_vector(G_W-1 downto 0) := (others => '0');
    signal prbs_r : std_logic_vector(G_W-1 downto 0) := (others => '0');
    signal vout_r : std_logic := '0';
    signal lout_r : std_logic := '0';
begin
    assert (G_TAP >= 1) and (G_TAP < G_N)
        report "prbs_add_scrambler: G_TAP phai nam trong [1, G_N-1]" severity failure;
    assert G_N <= 31
        report "prbs_add_scrambler: G_N toi da 31" severity failure;

    process(clk)
        variable v  : std_logic_vector(G_N downto 1);
        variable p  : std_logic;
        variable fb : std_logic;
    begin
        if rising_edge(clk) then
            if rst = '1' then
                st     <= C_SEED;
                dout_r <= (others => '0');
                prbs_r <= (others => '0');
                vout_r <= '0';
                lout_r <= '0';
            else
                vout_r <= ce;              -- dout cap nhat o canh nay -> hop le o chu ky sau
                lout_r <= ce and load;

                if ce = '1' and load = '1' then
                    -- Dong bo khung: nap seed, du lieu di qua khong xao tron
                    st     <= C_SEED;
                    dout_r <= din;
                    prbs_r <= (others => '0');
                elsif ce = '1' then
                    -- Unroll G_W buoc LFSR trong mot chu ky clock.
                    -- Cong cu tong hop tu rut gon thanh mang XOR.
                    v := st;
                    for i in G_W-1 downto 0 loop
                        p         := v(G_N);
                        dout_r(i) <= din(i) xor p;
                        prbs_r(i) <= p;
                        fb        := v(G_N) xor v(G_TAP);
                        v         := v(G_N-1 downto 1) & fb;
                    end loop;
                    st <= v;
                end if;
            end if;
        end if;
    end process;

    dout <= dout_r;
    vout <= vout_r;
    lout <= lout_r;
    prbs <= prbs_r;
end rtl;
