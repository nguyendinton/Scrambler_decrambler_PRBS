--------------------------------------------------------------------------------
-- File : tb_simple.vhd
-- Mo ta: Testbench don gian: 1 scrambler (TX) -> kenh -> 1 descrambler (RX)
--   Test 1: din = 0  -> data_out phai dung chuoi PRBS-7 chuan (FE 04 18 51 ...)
--   Test 2: du lieu bat ky -> data_rec = data_in (tre 2 clock)
--   Test 3: dao 1 bit tren kenh -> data_rec sai dung 1 bit
-- Run Time: Run All
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_simple is
end tb_simple;

architecture sim of tb_simple is
    constant T : time := 10 ns;

    -- 64 bit dau cua PRBS-7 chuan SONET (1 + x^6 + x^7, seed 1111111)
    constant PRBS_REF : std_logic_vector(0 to 63) :=
        x"FE041851E459D4FA";
    constant PATTERN  : std_logic_vector(0 to 15) := "1011001110001011";

    signal clk      : std_logic := '0';
    signal rst      : std_logic := '1';
    signal data_in  : std_logic_vector(0 downto 0) := "0";
    signal data_out : std_logic_vector(0 downto 0);   -- tren kenh (da xao tron)
    signal tx_valid : std_logic;
    signal inj      : std_logic := '0';                -- chen loi
    signal channel  : std_logic_vector(0 downto 0);
    signal data_rec : std_logic_vector(0 downto 0);   -- sau giai xao tron
    signal rx_valid : std_logic;
    signal err_cnt  : integer := 0;
    signal done     : boolean := false;
begin
    clk <= '0' when done else not clk after T/2;   -- dung clock -> Run All tu dung

    -- SCRAMBLER (phia phat): data_out = data_in xor PRBS
    u_scrambler : entity work.prbs_add_scrambler
        port map (clk => clk, rst => rst, ce => '1', load => '0',
                  din => data_in, dout => data_out,
                  vout => tx_valid, lout => open, prbs => open);

    channel(0) <= data_out(0) xor inj;

    -- DESCRAMBLER (phia thu): data_rec = channel xor PRBS
    -- Cung entity voi scrambler vi (d xor p) xor p = d: additive descrambler
    -- la mot ban sao y het scrambler, chi can LFSR chay cung pha.
    u_descrambler : entity work.prbs_add_scrambler
        port map (clk => clk, rst => rst, ce => tx_valid, load => '0',
                  din => channel, dout => data_rec,
                  vout => rx_valid, lout => open, prbs => open);

    -- So sanh data_rec voi data_in tre 2 clock (TX 1 clock + RX 1 clock)
    check : process(clk)
        variable d1, d2 : std_logic := '0';
    begin
        if rising_edge(clk) then
            if rx_valid = '1' and data_rec(0) /= d2 then
                err_cnt <= err_cnt + 1;
            end if;
            d2 := d1;
            d1 := data_in(0);
        end if;
    end process;

    stim : process
        variable e : integer;
    begin
        wait for 3*T;
        wait until rising_edge(clk);
        rst <= '0';

        -- Test 1: din = 0 -> data_out = PRBS
        e := 0;
        for k in 0 to 63 loop
            data_in <= "0";
            wait until rising_edge(clk);
            wait for 1 ns;
            if data_out(0) /= PRBS_REF(k) then e := e + 1; end if;
        end loop;
        assert e = 0 report "Test 1 FAIL: sai " & integer'image(e) & " bit PRBS" severity error;
        if e = 0 then report "Test 1 PASS: data_out = PRBS-7 chuan (FE 04 18 51 E4 59 D4 FA)"; end if;

        -- Test 2: du lieu bat ky
        for r in 1 to 8 loop
            for k in 0 to 15 loop
                data_in(0) <= PATTERN(k);
                wait until rising_edge(clk);
                wait for 1 ns;
            end loop;
        end loop;
        wait for 3*T;
        assert err_cnt = 0 report "Test 2 FAIL: " & integer'image(err_cnt) & " loi" severity error;
        if err_cnt = 0 then report "Test 2 PASS: data_rec = data_in, 0 loi"; end if;

        -- Test 3: dao 1 bit tren kenh
        inj <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        inj <= '0';
        for k in 1 to 30 loop
            data_in(0) <= PATTERN(k mod 16);
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;
        wait for 3*T;
        assert err_cnt = 1 report "Test 3 FAIL: " & integer'image(err_cnt) & " loi (mong doi 1)" severity error;
        if err_cnt = 1 then report "Test 3 PASS: 1 loi tren kenh -> 1 loi o data_rec"; end if;

        report "Simulation completed";
        done <= true;
        wait;
    end process;
end sim;