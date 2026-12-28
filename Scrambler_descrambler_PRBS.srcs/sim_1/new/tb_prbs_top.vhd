--------------------------------------------------------------------------------
-- File : tb_prbs_top.vhd
-- Mo ta: Kiem tra top-level nhu thao tac tren board (SW/BTN/LED), voi
--        generic thu nho de mo phong nhanh. Dem so bit loi bang cach lay mau
--        LED2 ngay sau moi lan LED3 (nhip bit) dao trang thai.
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_prbs_top is
end tb_prbs_top;

architecture sim of tb_prbs_top is
    constant CLK_PERIOD : time := 10 ns;
    constant TICK_DIV   : positive := 8;

    signal clk : std_logic := '0';
    signal sw  : std_logic_vector(3 downto 0) := "0001";
    signal btn : std_logic_vector(2 downto 0) := "000";
    signal led : std_logic_vector(3 downto 0);
    signal sim_done : boolean := false;

    signal err_bits  : integer := 0;
    signal n_bits    : integer := 0;
    signal clr_count : boolean := false;
begin
    uut : entity work.prbs_top
        generic map (G_TICK_DIV => TICK_DIV, G_DEB_CYC => 3, G_STRETCH => 1)
        port map (clk => clk, sw => sw, btn => btn, led => led);

    clk_gen : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    -- Moi lan LED3 doi trang thai = 1 bit moi o RX; LED2 luc do = loi cua bit do
    counter : process
    begin
        wait on led(3), clr_count;
        if clr_count then
            err_bits <= 0;
            n_bits   <= 0;
        elsif led(3)'event then
            wait for 1 ns;
            n_bits <= n_bits + 1;
            if led(2) = '1' then
                err_bits <= err_bits + 1;
            end if;
        end if;
    end process;

    stim : process
        variable n_fail : integer := 0;

        procedure bits(n : integer) is      -- cho n bit (che do cham)
        begin
            for i in 1 to n * TICK_DIV loop
                wait until falling_edge(clk);
            end loop;
        end procedure;

        procedure press(i : integer) is
        begin
            btn(i) <= '1';
            for k in 1 to 10 loop wait until falling_edge(clk); end loop;
            btn(i) <= '0';
            for k in 1 to 10 loop wait until falling_edge(clk); end loop;
        end procedure;

        procedure clear is
        begin
            clr_count <= true;  wait for 1 ns;
            clr_count <= false; wait for 1 ns;
        end procedure;

        procedure check(ok : boolean; msg : string) is
        begin
            if ok then
                report "PASS  " & msg severity note;
            else
                report "FAIL  " & msg severity error;
                n_fail := n_fail + 1;
            end if;
        end procedure;
    begin
        -- Reset, che do cham, additive
        sw <= "0001";
        bits(3);
        sw(0) <= '0';
        bits(5);
        clear;

        -- 1) Khong co su co: doi SW1 nhieu lan, khong duoc co loi
        for r in 1 to 6 loop
            sw(1) <= not sw(1);
            bits(7);
        end loop;
        check(err_bits = 0 and n_bits > 30,
              "Top additive: " & integer'image(n_bits) & " bit, 0 loi khi khong co su co");

        -- 2) BTN0: chen 1 loi
        clear;
        press(0);
        bits(20);
        check(err_bits = 1, "Top additive BTN0: " & integer'image(err_bits) & " bit loi (mong doi 1)");

        -- 3) BTN1: truot bit -> loi lien tuc
        clear;
        press(1);
        sw(1) <= '1';
        bits(60);
        check(err_bits > 15, "Top additive BTN1 (truot bit): " & integer'image(err_bits) &
              " / " & integer'image(n_bits) & " bit loi");

        -- 4) BTN2: dong bo lai -> het loi
        press(2);
        bits(3);
        clear;
        bits(60);
        check(err_bits = 0, "Top additive BTN2 (dong bo lai): " & integer'image(err_bits) & " loi");

        -- 5) Self-sync: BTN0 -> 3 loi
        sw(2) <= '1';
        bits(10);
        clear;
        press(0);
        bits(20);
        check(err_bits = 3, "Top self-sync BTN0: " & integer'image(err_bits) & " bit loi (mong doi 3)");

        -- 6) Self-sync: BTN1 -> loi ngan roi tu het, khong can BTN2
        clear;
        press(1);
        bits(10);
        check(err_bits <= 7, "Top self-sync BTN1: " & integer'image(err_bits) & " loi trong 10 bit dau");
        clear;
        bits(50);
        check(err_bits = 0, "Top self-sync sau truot bit: tu phuc hoi, " &
              integer'image(err_bits) & " loi");

        -- 7) Toc do day du (SW3 = 1), additive
        sw(2) <= '0';
        sw(3) <= '1';
        for k in 1 to 20 loop wait until falling_edge(clk); end loop;
        clear;
        for r in 1 to 10 loop
            sw(1) <= not sw(1);
            for k in 1 to 37 loop wait until falling_edge(clk); end loop;
        end loop;
        press(0);
        for k in 1 to 50 loop wait until falling_edge(clk); end loop;
        check(err_bits = 1 and n_bits > 400,
              "Top 100 Mbit/s: " & integer'image(n_bits) & " bit, " &
              integer'image(err_bits) & " loi (mong doi 1 do BTN0)");

        if n_fail = 0 then
            report "===== TOP: TAT CA TEST PASS =====" severity note;
        else
            report "===== TOP: CO " & integer'image(n_fail) & " TEST FAIL =====" severity error;
        end if;
        sim_done <= true;
        wait;
    end process;
end sim;
