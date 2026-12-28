-- File : tb_prbs.vhd
-- Mo ta : Testbench tu kich clock, tu kiem tra (self-checking)
--         TC1: Kiem tra PRBS-7 co chu ky 127, dung recurrence va 64 bit '1'.
--         TC2: Kiem tra data_rec = data_in tre 2 chu ky clock.
-- DUT  : prbs7_scrambler.vhd (ban da sua, TX/RX cung feedback bit 6 XOR bit 0)
-- Clock: 100 MHz (10 ns)
-- Run Time de xuat: 10 us
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_prbs is
end tb_prbs;

architecture sim of tb_prbs is
    constant CLK_PERIOD : time := 10 ns;
    constant PATTERN    : std_logic_vector(15 downto 0) := "1011001110001011";

    signal clk      : std_logic := '0';
    signal rst      : std_logic := '1';
    signal data_in  : std_logic := '0';
    signal data_out : std_logic;
    signal data_rec : std_logic;

    -- Pipeline tham chieu 3 mau:
    -- mau vao duoc lay tai canh len dau tien, den canh len thu ba
    -- thi data_rec cua DUT tuong ung voi mau do (do 2 FF dong bo + 1 FF output).
    signal din_pipe : std_logic_vector(2 downto 0) := (others => '0');

    -- Chi bat bo dem loi trong TC2; TC1 chi kiem tra chuoi PRBS.
    signal check_en : std_logic := '0';
    signal err_cnt  : integer := 0;
begin

    uut : entity work.prbs7_scrambler
        port map (
            clk      => clk,
            rst      => rst,
            data_in  => data_in,
            data_out => data_out,
            data_rec => data_rec
        );

    ---------------------------------------------------------------------------
    -- Clock 100 MHz
    ---------------------------------------------------------------------------
    clk_gen : process
    begin
        clk <= '0';
        wait for CLK_PERIOD / 2;
        clk <= '1';
        wait for CLK_PERIOD / 2;
    end process;

    ---------------------------------------------------------------------------
    -- Tao du lieu tham chieu co cung do tre voi DUT
    ---------------------------------------------------------------------------
    delay_proc : process(clk)
    begin
        if rising_edge(clk) then
            din_pipe <= din_pipe(1 downto 0) & data_in;
        end if;
    end process;

    ---------------------------------------------------------------------------
    -- So sanh tai canh xuong khi cac tin hieu da on dinh.
    -- Phep so sanh cung phat hien data_rec = 'X'/'U' vi no khac '0' va '1'.
    ---------------------------------------------------------------------------
    check_proc : process(clk)
    begin
        if falling_edge(clk) then
            if check_en = '1' then
                if (data_rec /= '0') and (data_rec /= '1') then
                    err_cnt <= err_cnt + 1;
                elsif data_rec /= din_pipe(2) then
                    err_cnt <= err_cnt + 1;
                end if;
            end if;
        end if;
    end process;

    ---------------------------------------------------------------------------
    -- Kich thich va kiem tra
    ---------------------------------------------------------------------------
    stim_proc : process
        type bit_array is array (0 to 507) of std_logic;
        variable cap             : bit_array;
        variable ones            : integer;
        variable period_mism     : integer;
        variable recurrence_mism : integer;
        variable binary_ok       : boolean;

        procedure send_bit(b : in std_logic) is
        begin
            -- Doi data_in tai canh xuong; DUT lay mau tai canh len tiep theo.
            data_in <= b;
            wait until falling_edge(clk);
        end procedure;

    begin
        -----------------------------------------------------------------------
        -- Reset: giu muc cao trong 6 chu ky
        -----------------------------------------------------------------------
        rst      <= '1';
        data_in  <= '0';
        check_en <= '0';

        for i in 1 to 6 loop
            wait until falling_edge(clk);
        end loop;
        rst <= '0';

        -- Cho bo dong bo reset, du lieu va LFSR on dinh
        for i in 1 to 10 loop
            wait until rising_edge(clk);
        end loop;
        wait until falling_edge(clk);

        -----------------------------------------------------------------------
        -- TC1: data_in = 0, kiem tra chu ky va dac tinh PRBS-7
        -----------------------------------------------------------------------
        for i in 0 to 507 loop
            wait until rising_edge(clk);
            wait for 1 ns; -- cho cac FF va tin hieu concurrent cap nhat
            cap(i) := data_out;
        end loop;

        period_mism     := 0;
        recurrence_mism := 0;
        ones            := 0;
        binary_ok       := true;

        -- Chuoi PRBS phai lap lai sau 127 bit
        for i in 0 to 380 loop
            if cap(i) /= cap(i + 127) then
                period_mism := period_mism + 1;
            end if;
        end loop;

        -- Kiem tra tat ca mau thu duoc la bit nhi phan hop le.
        for i in 0 to 507 loop
            if (cap(i) /= '0') and (cap(i) /= '1') then
                binary_ok := false;
            end if;
        end loop;

        -- Trong mot chu ky PRBS-7 co 64 bit '1' va 63 bit '0'.
        for i in 0 to 126 loop
            if cap(i) = '1' then
                ones := ones + 1;
            end if;
        end loop;

        -- V?i feedback bit 6 XOR bit 0 va cach dich cua DUT:
        -- PRBS thoa recurrence s(n+7) = s(n) XOR s(n+6).
        for i in 0 to 119 loop
            if cap(i + 7) /= (cap(i) xor cap(i + 6)) then
                recurrence_mism := recurrence_mism + 1;
            end if;
        end loop;

        if (period_mism = 0) and
           (recurrence_mism = 0) and
           (ones = 64) and
           binary_ok then
            report "TC1 PASSED: PRBS-7 period=127, recurrence OK, 64 ones / 63 zeros"
                severity note;
        else
            report "TC1 FAILED: period mismatches=" & integer'image(period_mism) &
                   ", recurrence mismatches=" & integer'image(recurrence_mism) &
                   ", ones=" & integer'image(ones) &
                   ", binary samples valid=" & boolean'image(binary_ok)
                severity error;
        end if;

        -----------------------------------------------------------------------
        -- TC2: kiem tra du lieu giai xao tron
        -----------------------------------------------------------------------
        -- Bat kiem tra sau TC1 de bo dem loi chi phan anh TC2.
        wait until falling_edge(clk);
        check_en <= '1';

        for i in 1 to 40 loop
            send_bit('1');
        end loop;

        for i in 1 to 40 loop
            send_bit('0');
        end loop;

        for r in 1 to 8 loop
            for j in 15 downto 0 loop
                send_bit(PATTERN(j));
            end loop;
        end loop;

        -- Dua 0 vao de lam rong pipeline sau bit cuoi cung
        for i in 1 to 30 loop
            send_bit('0');
        end loop;

        -- Cho pipeline on dinh va cac lan so sanh cuoi cung hoan tat
        wait for 5 * CLK_PERIOD;
        check_en <= '0';

        if err_cnt = 0 then
            report "TC2 PASSED: data_rec matches delayed data_in, 0 errors"
                severity note;
        else
            report "TC2 FAILED: errors=" & integer'image(err_cnt)
                severity error;
        end if;

        assert err_cnt = 0
            report "Descrambler output mismatch or unknown value detected"
            severity failure;

        report "Simulation completed" severity note;
        wait;
    end process;

end sim;
