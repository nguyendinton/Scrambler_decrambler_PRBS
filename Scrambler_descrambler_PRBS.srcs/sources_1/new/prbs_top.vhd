--------------------------------------------------------------------------------
-- File    : prbs_top.vhd
-- Mo ta   : Top-level demo Scrambler/Descrambler PRBS-7 tren Arty A7-35T
--           (xc7a35ticsg324-1L, clock 100 MHz).
--
--   TX ---> [kenh: co the chen loi] ---> RX ---> so sanh voi du lieu goc
--   Hai duong chay song song: additive (frame-sync) va multiplicative
--   (self-sync); SW2 chon duong hien thi.
--
-- Giao dien:
--   SW0  : reset (muc cao)
--   SW1  : du lieu vao
--   SW2  : 0 = additive, 1 = multiplicative (self-synchronizing)
--   SW3  : 0 = cham (G_TICK_DIV, mac dinh 2 bit/s, nhin duoc tren LED)
--          1 = toc do day du 100 Mbit/s
--   BTN0 : chen 1 loi bit vao kenh
--   BTN1 : truot bit (RX bo lo 1 bit) -> mat dong bo
--   BTN2 : dong bo lai (xung dong bo khung cho duong additive)
--   LED0 : bit tren kenh (da xao tron)
--   LED1 : bit sau giai xao tron
--   LED2 : co loi (LED1 khac du lieu goc); keo dai G_STRETCH chu ky
--          de van nhin thay khi chay 100 Mbit/s
--   LED3 : nhip bit (dao trang thai moi bit)
--
-- Thi nghiem goi y:
--   1) Additive, BTN0 -> LED2 nhay 1 lan   (1 loi -> 1 loi)
--   2) Self-sync, BTN0 -> LED2 nhay 3 lan  (1 loi -> 3 loi, o bit n, n+6, n+7)
--   3) Additive, BTN1 -> LED2 nhay lien tuc (mat dong bo vinh vien)
--      -> BTN2 -> het loi
--   4) Self-sync, BTN1 -> loi toi da 7 bit roi tu het
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity prbs_top is
    generic (
        G_TICK_DIV : positive := 50_000_000;  -- 100 MHz / 50e6 = 2 bit/s
        G_DEB_CYC  : positive := 1_000_000;   -- 10 ms chong doi phim
        G_STRETCH  : positive := 10_000_000   -- 100 ms keo dai LED loi
    );
    port (
        clk : in  std_logic;
        sw  : in  std_logic_vector(3 downto 0);
        btn : in  std_logic_vector(2 downto 0);
        led : out std_logic_vector(3 downto 0)
    );
end prbs_top;

architecture rtl of prbs_top is
    -- Dong bo hoa ngo vao bat dong bo
    signal sw_m, sw_s   : std_logic_vector(3 downto 0) := (others => '0');
    signal btn_m, btn_s : std_logic_vector(2 downto 0) := (others => '0');
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of sw_m, sw_s, btn_m, btn_s : signal is "TRUE";

    signal rst, din, mode_ss, fast : std_logic;

    -- Chong doi phim + phat hien canh len
    type cnt_arr_t is array (0 to 2) of integer range 0 to G_DEB_CYC;
    signal deb_cnt   : cnt_arr_t := (others => 0);
    signal btn_st    : std_logic_vector(2 downto 0) := (others => '0');
    signal btn_st_d  : std_logic_vector(2 downto 0) := (others => '0');
    signal btn_rise  : std_logic_vector(2 downto 0);

    -- Bo tao nhip bit
    signal tick_cnt : integer range 0 to G_TICK_DIV-1 := 0;
    signal ce       : std_logic := '0';

    -- Yeu cau tu nut nhan, giu den khi duoc dung
    signal inj_req, slip_req, sync_req : std_logic := '0';
    signal inj_now, slip_now           : std_logic;

    -- Duong additive
    signal a_tx_d, a_tx_v, a_tx_l : std_logic;
    signal a_tx_in, a_rx_in       : std_logic_vector(0 downto 0);
    signal a_tx_dv, a_rx_dv       : std_logic_vector(0 downto 0);
    signal a_ch, a_rx_ce          : std_logic;
    signal a_rx_d, a_rx_v         : std_logic;

    -- Duong multiplicative
    signal s_tx_d, s_tx_v : std_logic;
    signal s_ch, s_rx_ce  : std_logic;
    signal s_rx_d, s_rx_v : std_logic;

    -- Tham chieu de so sanh (di cung nhip voi pipeline TX -> RX)
    signal ref1, ref2 : std_logic := '0';

    -- Hien thi
    signal ch_sel, rx_sel, rx_v_sel : std_logic;
    signal err_hold  : std_logic := '0';
    signal str_cnt   : integer range 0 to G_STRETCH := 0;
    signal beat      : std_logic := '0';
begin
    ---------------------------------------------------------------------------
    -- Dong bo hoa 2 tang
    ---------------------------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            sw_m  <= sw;   sw_s  <= sw_m;
            btn_m <= btn;  btn_s <= btn_m;
        end if;
    end process;

    rst     <= sw_s(0);
    din     <= sw_s(1);
    mode_ss <= sw_s(2);
    fast    <= sw_s(3);

    ---------------------------------------------------------------------------
    -- Chong doi phim: trang thai chi doi khi on dinh G_DEB_CYC chu ky
    ---------------------------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            for i in 0 to 2 loop
                if btn_s(i) = btn_st(i) then
                    deb_cnt(i) <= 0;
                elsif deb_cnt(i) = G_DEB_CYC - 1 then
                    btn_st(i)  <= btn_s(i);
                    deb_cnt(i) <= 0;
                else
                    deb_cnt(i) <= deb_cnt(i) + 1;
                end if;
            end loop;
            btn_st_d <= btn_st;
        end if;
    end process;
    btn_rise <= btn_st and not btn_st_d;

    ---------------------------------------------------------------------------
    -- Nhip bit: ce = 1 moi chu ky (fast) hoac 1 xung / G_TICK_DIV chu ky
    ---------------------------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                tick_cnt <= 0;
                ce       <= '0';
            elsif fast = '1' then
                tick_cnt <= 0;
                ce       <= '1';
            elsif tick_cnt = G_TICK_DIV - 1 then
                tick_cnt <= 0;
                ce       <= '1';
            else
                tick_cnt <= tick_cnt + 1;
                ce       <= '0';
            end if;
        end if;
    end process;

    ---------------------------------------------------------------------------
    -- Yeu cau tu nut nhan
    --   inj/slip: tieu thu tai nhip RX (a_tx_v), sync: tieu thu tai nhip TX (ce)
    ---------------------------------------------------------------------------
    inj_now  <= inj_req  and a_tx_v;
    slip_now <= slip_req and a_tx_v;

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                inj_req  <= '0';
                slip_req <= '0';
                sync_req <= '0';
            else
                if a_tx_v = '1' then inj_req  <= '0'; end if;
                if a_tx_v = '1' then slip_req <= '0'; end if;
                if ce     = '1' then sync_req <= '0'; end if;
                if btn_rise(0) = '1' then inj_req  <= '1'; end if;
                if btn_rise(1) = '1' then slip_req <= '1'; end if;
                if btn_rise(2) = '1' then sync_req <= '1'; end if;
            end if;
        end if;
    end process;

    ---------------------------------------------------------------------------
    -- Duong 1: additive scrambler (TX) -> kenh -> additive descrambler (RX)
    --   RX KHONG dung chung reset/seed voi TX de "an gian": no chi biet
    --   bit nao hop le (vout) va bit nao la dong bo khung (lout) qua kenh.
    ---------------------------------------------------------------------------
    a_tx_in(0) <= din;

    u_add_tx : entity work.prbs_add_scrambler
        generic map (G_N => 7, G_TAP => 6, G_W => 1)
        port map (clk => clk, rst => rst, ce => ce, load => sync_req,
                  din => a_tx_in, dout => a_tx_dv, vout => a_tx_v,
                  lout => a_tx_l, prbs => open);
    a_tx_d <= a_tx_dv(0);

    -- BTN0/BTN1 chi tac dong len duong dang hien thi (SW2)
    a_ch    <= a_tx_d xor (inj_now and not mode_ss);        -- kenh truyen + chen loi
    a_rx_ce <= a_tx_v and not (slip_now and not mode_ss);   -- truot bit: RX bo lo 1 bit

    a_rx_in(0) <= a_ch;

    u_add_rx : entity work.prbs_add_scrambler
        generic map (G_N => 7, G_TAP => 6, G_W => 1)
        port map (clk => clk, rst => rst, ce => a_rx_ce, load => a_tx_l,
                  din => a_rx_in, dout => a_rx_dv, vout => a_rx_v,
                  lout => open, prbs => open);
    a_rx_d <= a_rx_dv(0);

    ---------------------------------------------------------------------------
    -- Duong 2: multiplicative (self-synchronizing)
    ---------------------------------------------------------------------------
    u_ss_tx : entity work.prbs_ss_scrambler
        generic map (G_N => 7, G_TAP => 6, G_DESCRAMBLE => false)
        port map (clk => clk, rst => rst, ce => ce, din => din,
                  dout => s_tx_d, vout => s_tx_v);

    s_ch    <= s_tx_d xor (inj_now and mode_ss);
    s_rx_ce <= s_tx_v and not (slip_now and mode_ss);

    u_ss_rx : entity work.prbs_ss_scrambler
        generic map (G_N => 7, G_TAP => 6, G_DESCRAMBLE => true)
        port map (clk => clk, rst => rst, ce => s_rx_ce, din => s_ch,
                  dout => s_rx_d, vout => s_rx_v);

    ---------------------------------------------------------------------------
    -- Tham chieu: tre du lieu goc dung bang do tre TX + RX
    ---------------------------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                ref1 <= '0';
                ref2 <= '0';
            else
                if ce = '1'     then ref1 <= din;  end if;
                if a_tx_v = '1' then ref2 <= ref1; end if;
            end if;
        end if;
    end process;

    ---------------------------------------------------------------------------
    -- Chon duong hien thi, phat hien loi, keo dai LED loi
    ---------------------------------------------------------------------------
    ch_sel   <= s_ch   when mode_ss = '1' else a_ch;
    rx_sel   <= s_rx_d when mode_ss = '1' else a_rx_d;
    rx_v_sel <= s_rx_v when mode_ss = '1' else a_rx_v;

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                err_hold <= '0';
                str_cnt  <= 0;
                beat     <= '0';
            else
                if rx_v_sel = '1' then
                    err_hold <= rx_sel xor ref2;
                    beat     <= not beat;
                end if;

                if rx_v_sel = '1' and (rx_sel xor ref2) = '1' then
                    str_cnt <= G_STRETCH;
                elsif str_cnt /= 0 then
                    str_cnt <= str_cnt - 1;
                end if;
            end if;
        end if;
    end process;

    led(0) <= ch_sel;
    led(1) <= rx_sel;
    led(2) <= '1' when (err_hold = '1') or (str_cnt /= 0) else '0';
    led(3) <= beat;
end rtl;
