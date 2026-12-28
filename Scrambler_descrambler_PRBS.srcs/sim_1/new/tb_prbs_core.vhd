--------------------------------------------------------------------------------
-- File : tb_prbs_core.vhd
-- Mo ta: Testbench tu kiem tra cho prbs_add_scrambler va prbs_ss_scrambler.
--        Mo hinh tham chieu (golden model) DOC LAP voi DUT: chuoi PRBS tinh
--        bang he thuc truy hoi o(n) = o(n-6) xor o(n-7) tren mang, va doi
--        chieu voi 8 byte dau cua chuoi SONET/SDH chuan (FE 04 18 51 ...).
--
--   T1 : Chuoi PRBS cua TX khop chuan SONET; chu ky 127, 64 bit '1'
--   T2 : Ban song song 8 bit/clock cho cung chuoi voi ban noi tiep
--   T3 : Du lieu ngau nhien 2000 bit: data_out = din xor PRBS, data_rec = din
--   T4 : "Killer pattern": din = PRBS -> kenh toan 0 (diem yeu additive)
--   T5 : 1 loi tren kenh -> additive: 1 loi, self-sync: 3 loi (n, n+6, n+7)
--   T6 : Truot bit -> additive mat dong bo den khi co xung dong bo khung,
--        self-sync tu phuc hoi trong <= 7 bit
-- Chay: Run All (tu dung khi xong).
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;

entity tb_prbs_core is
end tb_prbs_core;

architecture sim of tb_prbs_core is
    constant CLK_PERIOD : time := 10 ns;
    constant NMAX       : integer := 4096;

    -- 64 bit dau cua scrambler SONET/SDH 1 + x^6 + x^7, seed 1111111
    constant SONET_REF : std_logic_vector(0 to 63) :=
        "11111110" & "00000100" & "00011000" & "01010001" &   -- FE 04 18 51
        "11100100" & "01011001" & "11010100" & "11111010";    -- E4 59 D4 FA

    type bit_arr  is array (0 to NMAX-1) of std_logic;
    type byte_arr is array (0 to 255) of std_logic_vector(7 downto 0);

    -- Golden model: m-sequence theo he thuc truy hoi
    function make_ref return bit_arr is
        variable r : bit_arr;
    begin
        for n in 0 to 6 loop
            r(n) := '1';                               -- 7 bit dau = seed
        end loop;
        for n in 7 to NMAX-1 loop
            r(n) := r(n-6) xor r(n-7);
        end loop;
        return r;
    end function;
    constant REF : bit_arr := make_ref;

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal sim_done : boolean := false;

    -- Additive noi tiep: TX -> kenh -> RX
    signal t_ce, t_load : std_logic := '0';
    signal t_din        : std_logic_vector(0 downto 0) := "0";
    signal t_dout       : std_logic_vector(0 downto 0);
    signal t_v, t_l     : std_logic;
    signal a_ch_v       : std_logic_vector(0 downto 0);
    signal a_rx_ce      : std_logic;
    signal a_rx_dout    : std_logic_vector(0 downto 0);
    signal a_rx_v       : std_logic;

    -- Additive song song 8 bit
    signal t8_ce   : std_logic := '0';
    signal t8_din  : std_logic_vector(7 downto 0) := (others => '0');
    signal t8_dout : std_logic_vector(7 downto 0);
    signal t8_v    : std_logic;

    -- Self-synchronizing
    signal s_tx_d, s_tx_v : std_logic;
    signal s_ch, s_rx_ce  : std_logic;
    signal s_rx_d, s_rx_v : std_logic;

    -- Mo hinh kenh: chen loi / truot bit tai chi so bit TX cho truoc
    signal inj_idx, slip_idx : integer := -1;
    signal a_inj, s_inj, a_slip, s_slip : std_logic;

    -- Bo ghi ngo ra (monitor)
    signal a_tx_cap, a_rx_cap, s_tx_cap, s_rx_cap : bit_arr := (others => '0');
    signal a_tx_n, a_rx_n, s_tx_n, s_rx_n, t8_n   : integer := 0;
    signal t8_cap : byte_arr := (others => (others => '0'));
begin
    ---------------------------------------------------------------------------
    -- DUT
    ---------------------------------------------------------------------------
    u_add_tx : entity work.prbs_add_scrambler
        generic map (G_N => 7, G_TAP => 6, G_W => 1)
        port map (clk => clk, rst => rst, ce => t_ce, load => t_load,
                  din => t_din, dout => t_dout, vout => t_v, lout => t_l,
                  prbs => open);

    a_inj   <= '1' when (t_v = '1' and a_tx_n = inj_idx)  else '0';
    a_slip  <= '1' when (t_v = '1' and a_tx_n = slip_idx) else '0';
    a_ch_v(0) <= t_dout(0) xor a_inj;
    a_rx_ce <= t_v and not a_slip;

    u_add_rx : entity work.prbs_add_scrambler
        generic map (G_N => 7, G_TAP => 6, G_W => 1)
        port map (clk => clk, rst => rst, ce => a_rx_ce, load => t_l,
                  din => a_ch_v, dout => a_rx_dout, vout => a_rx_v, lout => open,
                  prbs => open);

    u_add_tx8 : entity work.prbs_add_scrambler
        generic map (G_N => 7, G_TAP => 6, G_W => 8)
        port map (clk => clk, rst => rst, ce => t8_ce, load => '0',
                  din => t8_din, dout => t8_dout, vout => t8_v, lout => open,
                  prbs => open);

    u_ss_tx : entity work.prbs_ss_scrambler
        generic map (G_N => 7, G_TAP => 6, G_DESCRAMBLE => false)
        port map (clk => clk, rst => rst, ce => t_ce, din => t_din(0),
                  dout => s_tx_d, vout => s_tx_v);

    s_inj   <= '1' when (s_tx_v = '1' and s_tx_n = inj_idx)  else '0';
    s_slip  <= '1' when (s_tx_v = '1' and s_tx_n = slip_idx) else '0';
    s_ch    <= s_tx_d xor s_inj;
    s_rx_ce <= s_tx_v and not s_slip;

    u_ss_rx : entity work.prbs_ss_scrambler
        generic map (G_N => 7, G_TAP => 6, G_DESCRAMBLE => true)
        port map (clk => clk, rst => rst, ce => s_rx_ce, din => s_ch,
                  dout => s_rx_d, vout => s_rx_v);

    ---------------------------------------------------------------------------
    -- Clock (dung khi mo phong xong)
    ---------------------------------------------------------------------------
    clk_gen : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    ---------------------------------------------------------------------------
    -- Monitor: ghi lai moi bit hop le (theo vout) vao mang
    ---------------------------------------------------------------------------
    monitor : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                a_tx_n <= 0; a_rx_n <= 0; s_tx_n <= 0; s_rx_n <= 0; t8_n <= 0;
            else
                if t_v = '1' then
                    a_tx_cap(a_tx_n) <= t_dout(0);   a_tx_n <= a_tx_n + 1;
                end if;
                if a_rx_v = '1' then
                    a_rx_cap(a_rx_n) <= a_rx_dout(0); a_rx_n <= a_rx_n + 1;
                end if;
                if s_tx_v = '1' then
                    s_tx_cap(s_tx_n) <= s_tx_d;      s_tx_n <= s_tx_n + 1;
                end if;
                if s_rx_v = '1' then
                    s_rx_cap(s_rx_n) <= s_rx_d;      s_rx_n <= s_rx_n + 1;
                end if;
                if t8_v = '1' then
                    t8_cap(t8_n) <= t8_dout;         t8_n <= t8_n + 1;
                end if;
            end if;
        end if;
    end process;

    ---------------------------------------------------------------------------
    -- Kich thich va kiem tra
    ---------------------------------------------------------------------------
    stim : process
        variable din_h  : bit_arr;
        variable din8_h : byte_arr;
        variable s1, s2 : positive := 42;
        variable rnd    : real;
        variable e1, e2, e3, cnt : integer;
        variable n_fail : integer := 0;
        variable pos    : integer;
        variable bits   : std_logic_vector(7 downto 0);

        impure function rand_bit return std_logic is
        begin
            uniform(s1, s2, rnd);
            if rnd > 0.5 then return '1'; else return '0'; end if;
        end function;

        procedure do_reset is
        begin
            t_ce <= '0'; t8_ce <= '0'; t_load <= '0';
            inj_idx <= -1; slip_idx <= -1;
            rst <= '1';
            for i in 1 to 3 loop wait until falling_edge(clk); end loop;
            rst <= '0';
            wait until falling_edge(clk);
        end procedure;

        -- Gui 1 bit vao TX (additive + self-sync), doi o canh xuong
        procedure send(b : std_logic; ld : std_logic := '0') is
        begin
            t_din(0) <= b;
            t_load   <= ld;
            t_ce     <= '1';
            wait until falling_edge(clk);
            t_ce     <= '0';
            t_load   <= '0';
        end procedure;

        procedure flush is
        begin
            for i in 1 to 4 loop wait until falling_edge(clk); end loop;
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
        -----------------------------------------------------------------------
        -- Kiem tra chinh golden model (chu ky 127, can bang 64/63)
        -----------------------------------------------------------------------
        e1 := 0; cnt := 0;
        for n in 0 to 126 loop
            if REF(n) /= REF(n + 127) then e1 := e1 + 1; end if;
            if REF(n) = '1' then cnt := cnt + 1; end if;
        end loop;
        e2 := 0;
        for n in 0 to 63 loop
            if REF(n) /= SONET_REF(n) then e2 := e2 + 1; end if;
        end loop;
        check(e1 = 0 and cnt = 64 and e2 = 0,
              "T0 golden model: chu ky 127, 64 bit '1', khop SONET FE 04 18 51 E4 59 D4 FA");

        -----------------------------------------------------------------------
        -- T1: TX voi din = 0 phai phat dung chuoi PRBS chuan
        -----------------------------------------------------------------------
        do_reset;
        for k in 0 to 253 loop
            send('0');
        end loop;
        flush;
        e1 := 0;
        for k in 0 to 253 loop
            if a_tx_cap(k) /= REF(k) then e1 := e1 + 1; end if;
        end loop;
        check(a_tx_n = 254 and e1 = 0,
              "T1 TX PRBS-7 khop chuan SONET 1+x^6+x^7 (254 bit, sai=" &
              integer'image(e1) & ")");

        -----------------------------------------------------------------------
        -- T2: ban song song 8 bit/clock
        -----------------------------------------------------------------------
        do_reset;
        for b in 0 to 63 loop
            if b < 16 then
                bits := (others => '0');               -- 16 byte 0: thay ro FE 04 18 ...
            else
                for i in 7 downto 0 loop bits(i) := rand_bit; end loop;
            end if;
            din8_h(b) := bits;
            t8_din <= bits;
            t8_ce  <= '1';
            wait until falling_edge(clk);
        end loop;
        t8_ce <= '0';
        flush;
        e1 := 0;
        for b in 0 to 63 loop
            for i in 7 downto 0 loop
                -- bit 7 (MSB) la bit den truoc
                if t8_cap(b)(i) /= (din8_h(b)(i) xor REF(8*b + (7-i))) then
                    e1 := e1 + 1;
                end if;
            end loop;
        end loop;
        check(t8_n = 64 and e1 = 0 and t8_cap(0) = x"FE" and t8_cap(1) = x"04",
              "T2 song song 8 bit/clk = noi tiep (64 byte, byte dau FE 04, sai=" &
              integer'image(e1) & ")");

        -----------------------------------------------------------------------
        -- T3: du lieu ngau nhien qua additive TX -> RX
        -----------------------------------------------------------------------
        do_reset;
        for k in 0 to 1999 loop
            din_h(k) := rand_bit;
            send(din_h(k));
        end loop;
        flush;
        e1 := 0; e2 := 0; e3 := 0;
        for k in 0 to 1999 loop
            if a_tx_cap(k) /= (din_h(k) xor REF(k)) then e1 := e1 + 1; end if;
            if a_rx_cap(k) /= din_h(k) then e2 := e2 + 1; end if;
            if s_rx_cap(k) /= din_h(k) then e3 := e3 + 1; end if;
        end loop;
        check(a_tx_n = 2000 and e1 = 0,
              "T3a data_out = din xor PRBS tung bit (2000 bit, sai=" & integer'image(e1) & ")");
        check(a_rx_n = 2000 and e2 = 0,
              "T3b additive: data_rec = din (sai=" & integer'image(e2) & ")");
        check(s_rx_n = 2000 and e3 = 0,
              "T3c self-sync: data_rec = din (sai=" & integer'image(e3) & ")");

        -----------------------------------------------------------------------
        -- T4: killer pattern - du lieu trung voi PRBS
        -----------------------------------------------------------------------
        do_reset;
        for k in 0 to 253 loop
            send(REF(k));
        end loop;
        flush;
        cnt := 0;
        for k in 0 to 253 loop
            if a_tx_cap(k) = '1' then cnt := cnt + 1; end if;
        end loop;
        check(cnt = 0,
              "T4 (diem yeu) din = PRBS -> kenh additive toan '0' trong 254 bit, so bit '1' = " &
              integer'image(cnt));

        -----------------------------------------------------------------------
        -- T5: 1 loi tren kenh tai bit 100
        -----------------------------------------------------------------------
        do_reset;
        inj_idx <= 100;
        for k in 0 to 299 loop
            din_h(k) := rand_bit;
            send(din_h(k));
        end loop;
        flush;
        e1 := 0; e2 := 0; pos := -1;
        for k in 0 to 299 loop
            if a_rx_cap(k) /= din_h(k) then e1 := e1 + 1; pos := k; end if;
            if s_rx_cap(k) /= din_h(k) then
                e2 := e2 + 1;
                report "      self-sync: loi tai bit " & integer'image(k) severity note;
            end if;
        end loop;
        check(e1 = 1 and pos = 100,
              "T5a additive: 1 loi kenh -> " & integer'image(e1) & " loi (bit " &
              integer'image(pos) & ")");
        check(e2 = 3 and s_rx_cap(100) /= din_h(100) and s_rx_cap(106) /= din_h(106)
              and s_rx_cap(107) /= din_h(107),
              "T5b self-sync: 1 loi kenh -> " & integer'image(e2) & " loi (bit 100, 106, 107)");

        -----------------------------------------------------------------------
        -- T6: truot bit tai bit 100, dong bo khung tai bit 400
        --     RX bo lo bit 100 -> a_rx_cap(j) ung voi bit TX (j+1) khi j >= 100
        -----------------------------------------------------------------------
        do_reset;
        slip_idx <= 100;
        for k in 0 to 599 loop
            din_h(k) := rand_bit;
            if k = 400 then send(din_h(k), '1'); else send(din_h(k)); end if;
        end loop;
        flush;
        e1 := 0; e2 := 0; e3 := 0; cnt := 0;
        for j in 0 to 598 loop
            if j < 100 then pos := j; else pos := j + 1; end if;
            if a_rx_cap(j) /= din_h(pos) then
                if pos < 400 then e1 := e1 + 1; else e2 := e2 + 1; end if;
            end if;
            if s_rx_cap(j) /= din_h(pos) then
                if pos <= 107 then e3 := e3 + 1; else cnt := cnt + 1; end if;
            end if;
        end loop;
        check(e1 > 100 and e2 = 0,
              "T6a additive: sau truot bit co " & integer'image(e1) &
              " loi / 299 bit (~50%), sau xung dong bo khung: " & integer'image(e2) & " loi");
        check(cnt = 0,
              "T6b self-sync: " & integer'image(e3) &
              " loi trong 7 bit sau truot, sau do " & integer'image(cnt) & " loi (tu phuc hoi)");

        -----------------------------------------------------------------------
        if n_fail = 0 then
            report "===== TAT CA TEST PASS =====" severity note;
        else
            report "===== CO " & integer'image(n_fail) & " TEST FAIL =====" severity error;
        end if;
        sim_done <= true;
        wait;
    end process;
end sim;
