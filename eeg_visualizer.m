function eeg_visualizer()
%EEG_VISUALIZER Interactive EEG viewer (MATLAB R2020b+, Signal Processing Toolbox).
%
%   Load a CSV (samples x channels, optional header / time column), then:
%     - set the sampling rate, band-pass range and optional 50/60 Hz notch
%     - scrub through the recording with a window-length + position slider
%     - watch raw / filtered traces, power spectrum (Welch), the five classic
%       EEG bands and relative band power for the current window
%     - play the recording back in real time at adjustable speed
%     - export the filtered channel to CSV or the current figure to PNG

    BANDS = struct('name', {'Delta','Theta','Alpha','Beta','Gamma'}, ...
                   'range', {[0.5 4],[4 8],[8 13],[13 30],[30 50]}, ...
                   'color', {[0.40 0.40 0.40],[0.17 0.45 0.70],[0.20 0.60 0.35], ...
                             [0.85 0.50 0.10],[0.70 0.20 0.30]});

    % ---------------- state ----------------
    data = [];            % channels x samples
    labels = {};          % channel names
    fs = 256;             % sampling rate (Hz)
    cache = struct('ch', 0, 'filt', [], 'bands', []);
    player = [];          % timer used for real-time playback

    % ---------------- UI ----------------
    fig = uifigure('Name', 'EEG Signal Visualizer', 'Position', [60 60 1280 760]);
    fig.CloseRequestFcn = @(~,~) onClose();

    root = uigridlayout(fig, [1 2]);
    root.ColumnWidth = {290, '1x'};
    root.Padding = [8 8 8 8];

    % ----- controls -----
    ctl = uigridlayout(root, [18 2]);
    ctl.RowHeight = repmat({26}, 1, 18);
    ctl.RowHeight{17} = '1x';
    ctl.ColumnWidth = {'1x', 90};
    ctl.Padding = [0 0 0 0];
    ctl.RowSpacing = 6;

    btnLoad = uibutton(ctl, 'Text', 'Load CSV...', 'ButtonPushedFcn', @(~,~) loadCSV());
    btnLoad.Layout.Row = 1; btnLoad.Layout.Column = [1 2];

    chkTime = uicheckbox(ctl, 'Text', 'First column is time (s)', 'Value', false);
    chkTime.Layout.Row = 2; chkTime.Layout.Column = [1 2];

    lblFs = uilabel(ctl, 'Text', 'Sampling rate (Hz)');
    lblFs.Layout.Row = 3; lblFs.Layout.Column = 1;
    edFs = uieditfield(ctl, 'numeric', 'Value', fs, 'Limits', [1 Inf], ...
        'LowerLimitInclusive', 'on', 'ValueChangedFcn', @(~,~) onParamChange());
    edFs.Layout.Row = 3; edFs.Layout.Column = 2;

    lblCh = uilabel(ctl, 'Text', 'Channel');
    lblCh.Layout.Row = 4; lblCh.Layout.Column = 1;
    ddCh = uidropdown(ctl, 'Items', {'-'}, 'ItemsData', 1, 'ValueChangedFcn', @(~,~) onParamChange());
    ddCh.Layout.Row = 4; ddCh.Layout.Column = 2;

    lblLo = uilabel(ctl, 'Text', 'Band-pass low (Hz)');
    lblLo.Layout.Row = 5; lblLo.Layout.Column = 1;
    edLo = uieditfield(ctl, 'numeric', 'Value', 1, 'Limits', [0 Inf], ...
        'ValueChangedFcn', @(~,~) onParamChange());
    edLo.Layout.Row = 5; edLo.Layout.Column = 2;

    lblHi = uilabel(ctl, 'Text', 'Band-pass high (Hz)');
    lblHi.Layout.Row = 6; lblHi.Layout.Column = 1;
    edHi = uieditfield(ctl, 'numeric', 'Value', 45, 'Limits', [0 Inf], ...
        'ValueChangedFcn', @(~,~) onParamChange());
    edHi.Layout.Row = 6; edHi.Layout.Column = 2;

    lblNotch = uilabel(ctl, 'Text', 'Notch filter');
    lblNotch.Layout.Row = 7; lblNotch.Layout.Column = 1;
    ddNotch = uidropdown(ctl, 'Items', {'Off','50 Hz','60 Hz'}, 'ItemsData', [0 50 60], ...
        'ValueChangedFcn', @(~,~) onParamChange());
    ddNotch.Layout.Row = 7; ddNotch.Layout.Column = 2;

    lblWin = uilabel(ctl, 'Text', 'Window length (s)');
    lblWin.Layout.Row = 8; lblWin.Layout.Column = 1;
    edWin = uieditfield(ctl, 'numeric', 'Value', 5, 'Limits', [0.5 Inf], ...
        'ValueChangedFcn', @(~,~) onWindowChange());
    edWin.Layout.Row = 8; edWin.Layout.Column = 2;

    lblPos = uilabel(ctl, 'Text', 'Position (s)');
    lblPos.Layout.Row = 9; lblPos.Layout.Column = 1;
    lblPosVal = uilabel(ctl, 'Text', '0.0', 'HorizontalAlignment', 'right');
    lblPosVal.Layout.Row = 9; lblPosVal.Layout.Column = 2;

    sldPos = uislider(ctl, 'Limits', [0 1], 'Value', 0, 'MajorTicks', [], 'MinorTicks', [], ...
        'ValueChangingFcn', @(~,evt) onSlide(evt.Value), ...
        'ValueChangedFcn', @(s,~) onSlide(s.Value));
    sldPos.Layout.Row = 10; sldPos.Layout.Column = [1 2];

    chkDC = uicheckbox(ctl, 'Text', 'Remove DC offset', 'Value', true, ...
        'ValueChangedFcn', @(~,~) onParamChange());
    chkDC.Layout.Row = 11; chkDC.Layout.Column = [1 2];

    btnPlay = uibutton(ctl, 'Text', 'Start real-time playback', 'ButtonPushedFcn', @(~,~) togglePlay());
    btnPlay.Layout.Row = 12; btnPlay.Layout.Column = [1 2];

    lblSpd = uilabel(ctl, 'Text', 'Playback speed (x)');
    lblSpd.Layout.Row = 13; lblSpd.Layout.Column = 1;
    ddSpd = uidropdown(ctl, 'Items', {'0.25','0.5','1','2','4'}, 'ItemsData', [0.25 0.5 1 2 4], 'Value', 1);
    ddSpd.Layout.Row = 13; ddSpd.Layout.Column = 2;

    btnCsv = uibutton(ctl, 'Text', 'Export filtered channel (CSV)', 'ButtonPushedFcn', @(~,~) exportCSV());
    btnCsv.Layout.Row = 14; btnCsv.Layout.Column = [1 2];

    btnPng = uibutton(ctl, 'Text', 'Save plots (PNG)', 'ButtonPushedFcn', @(~,~) exportPNG());
    btnPng.Layout.Row = 15; btnPng.Layout.Column = [1 2];

    lblStatus = uilabel(ctl, 'Text', 'No data loaded.', 'WordWrap', 'on', 'VerticalAlignment', 'top');
    lblStatus.Layout.Row = [16 18]; lblStatus.Layout.Column = [1 2];

    % ----- plots -----
    tabs = uitabgroup(root);
    tabMain = uitab(tabs, 'Title', 'Signals & Spectrum');
    tabBands = uitab(tabs, 'Title', 'EEG Bands');

    g1 = uigridlayout(tabMain, [3 2]);
    g1.RowHeight = {'1x','1x','1x'};
    axRaw = uiaxes(g1);  axRaw.Layout.Row = 1;  axRaw.Layout.Column = [1 2];
    axFilt = uiaxes(g1); axFilt.Layout.Row = 2; axFilt.Layout.Column = [1 2];
    axPsd = uiaxes(g1);  axPsd.Layout.Row = 3;  axPsd.Layout.Column = 1;
    axPow = uiaxes(g1);  axPow.Layout.Row = 3;  axPow.Layout.Column = 2;

    title(axRaw, 'Raw signal');            ylabel(axRaw, 'Amplitude');
    title(axFilt, 'Filtered signal');      ylabel(axFilt, 'Amplitude'); xlabel(axFilt, 'Time (s)');
    title(axPsd, 'Power spectral density (Welch)');
    xlabel(axPsd, 'Frequency (Hz)');       ylabel(axPsd, 'Power (dB)');
    title(axPow, 'Relative band power');   ylabel(axPow, '% of 0.5-50 Hz power');
    for ax = [axRaw axFilt axPsd axPow], grid(ax, 'on'); end

    hRaw = line(axRaw, NaN, NaN, 'Color', [0.17 0.45 0.70]);
    hFilt = line(axFilt, NaN, NaN, 'Color', [0.80 0.25 0.20]);
    hPsd = line(axPsd, NaN, NaN, 'Color', [0.20 0.60 0.35], 'LineWidth', 1.2);
    hPow = bar(axPow, 1:5, zeros(1, 5), 'FaceColor', 'flat');
    for i = 1:5, hPow.CData(i, :) = BANDS(i).color; end
    axPow.XTick = 1:5; axPow.XTickLabel = {BANDS.name};

    g2 = uigridlayout(tabBands, [5 1]);
    axBand = gobjects(1, 5); hBand = gobjects(1, 5);
    for i = 1:5
        axBand(i) = uiaxes(g2);
        axBand(i).Layout.Row = i;
        title(axBand(i), sprintf('%s (%g-%g Hz)', BANDS(i).name, BANDS(i).range));
        ylabel(axBand(i), 'Amplitude'); grid(axBand(i), 'on');
        hBand(i) = line(axBand(i), NaN, NaN, 'Color', BANDS(i).color);
    end
    xlabel(axBand(5), 'Time (s)');

    setControlsEnabled(false);

    % =====================================================================
    % Callbacks
    % =====================================================================
    function loadCSV()
        stopPlayback();
        [file, folder] = uigetfile({'*.csv;*.txt', 'EEG text data'; '*.*', 'All files'}, 'Select EEG data');
        figure(fig);
        if isequal(file, 0), return; end
        d = uiprogressdlg(fig, 'Title', 'Loading', 'Message', file, 'Indeterminate', 'on');
        try
            raw = readmatrix(fullfile(folder, file));
            raw = raw(:, any(~isnan(raw), 1));      % drop empty columns
            raw = raw(all(~isnan(raw), 2), :);      % drop incomplete rows
            if isempty(raw), error('File contains no numeric data.'); end

            if size(raw, 1) < size(raw, 2)          % channels x samples -> samples x channels
                raw = raw.';
            end

            newFs = [];
            if chkTime.Value && size(raw, 2) > 1
                t = raw(:, 1);
                dt = median(diff(t));
                if ~(dt > 0), error('Time column is not increasing.'); end
                newFs = 1 / dt;
                raw = raw(:, 2:end);
            end

            data = raw.';
            nCh = size(data, 1);
            labels = arrayfun(@(k) sprintf('Ch %d', k), 1:nCh, 'UniformOutput', false);
            ddCh.Items = labels;
            ddCh.ItemsData = 1:nCh;
            ddCh.Value = 1;

            if ~isempty(newFs), edFs.Value = newFs; end
            cache.ch = 0;
            setControlsEnabled(true);
            onParamChange();
            [~, nm] = fileparts(file);
            fig.Name = ['EEG Signal Visualizer - ' nm];
        catch ME
            uialert(fig, ME.message, 'Load error');
        end
        close(d);
    end

    function onParamChange()
        if isempty(data), return; end
        fs = edFs.Value;
        cache.ch = 0;                 % invalidate filtered-data cache
        onWindowChange();
    end

    function onWindowChange()
        if isempty(data), return; end
        total = size(data, 2) / fs;
        win = min(edWin.Value, total);
        maxStart = max(total - win, 1e-3);
        sldPos.Limits = [0 maxStart];
        sldPos.Value = min(sldPos.Value, maxStart);
        render();
    end

    function onSlide(v)
        sldPos.Value = v;
        render();
    end

    function togglePlay()
        if ~isempty(player) && isvalid(player)
            stopPlayback();
            return;
        end
        if isempty(data)
            uialert(fig, 'Load a CSV file first.', 'No data'); return;
        end
        period = 0.1;
        player = timer('ExecutionMode', 'fixedSpacing', 'Period', period, ...
            'TimerFcn', @(~,~) playStep(period));
        btnPlay.Text = 'Stop real-time playback';
        start(player);
    end

    function playStep(period)
        if ~isvalid(fig), return; end
        pos = sldPos.Value + period * ddSpd.Value;
        if pos >= sldPos.Limits(2)
            pos = sldPos.Limits(2);
            sldPos.Value = pos;
            render();
            stopPlayback();
            return;
        end
        sldPos.Value = pos;
        render();
    end

    function stopPlayback()
        if ~isempty(player) && isvalid(player)
            stop(player); delete(player);
        end
        player = [];
        if isvalid(btnPlay), btnPlay.Text = 'Start real-time playback'; end
    end

    function onClose()
        stopPlayback();
        delete(fig);
    end

    % =====================================================================
    % Processing
    % =====================================================================
    function ensureCache()
        ch = ddCh.Value;
        if cache.ch == ch, return; end
        x = double(data(ch, :));
        if chkDC.Value, x = x - mean(x); end

        [filt, msg] = applyFilters(x, fs, edLo.Value, edHi.Value, ddNotch.Value);
        nyq = fs / 2;
        bandSig = nan(5, numel(x));
        for k = 1:5
            r = BANDS(k).range;
            if r(1) < nyq
                bandSig(k, :) = bandpassSOS(x, fs, r(1), min(r(2), nyq * 0.99));
            end
        end
        cache.ch = ch; cache.raw = x; cache.filt = filt; cache.bands = bandSig;
        if ~isempty(msg), uialert(fig, msg, 'Filter notice', 'Icon', 'warning'); end
    end

    function render()
        if isempty(data) || ~isvalid(fig), return; end
        ensureCache();
        n = size(data, 2);
        i0 = max(1, round(sldPos.Value * fs) + 1);
        i1 = min(n, i0 + round(edWin.Value * fs) - 1);
        idx = i0:i1;
        t = (idx - 1) / fs;
        lblPosVal.Text = sprintf('%.1f / %.1f', sldPos.Value, n / fs);

        raw = cache.raw(idx);
        filt = cache.filt(idx);

        set(hRaw, 'XData', t, 'YData', raw);
        set(hFilt, 'XData', t, 'YData', filt);
        axRaw.XLim = t([1 end]); axFilt.XLim = t([1 end]);
        title(axRaw, sprintf('Raw signal - %s', labels{ddCh.Value}));

        % PSD + band power from the filtered window
        seg = filt(:);
        nfft = max(256, 2^nextpow2(min(numel(seg), round(2 * fs))));
        wlen = min(numel(seg), round(2 * fs));
        if wlen >= 16
            [pxx, f] = pwelch(seg, hamming(wlen), floor(wlen / 2), nfft, fs);
            set(hPsd, 'XData', f, 'YData', 10 * log10(pxx + eps));
            axPsd.XLim = [0 min(60, fs / 2)];
            total = bandArea(f, pxx, [0.5 min(50, fs / 2)]);
            rel = zeros(1, 5);
            for k = 1:5
                r = BANDS(k).range; r(2) = min(r(2), fs / 2);
                if r(1) < r(2), rel(k) = 100 * bandArea(f, pxx, r) / max(total, eps); end
            end
            hPow.YData = rel;
        end

        for k = 1:5
            set(hBand(k), 'XData', t, 'YData', cache.bands(k, idx));
            axBand(k).XLim = t([1 end]);
        end

        lblStatus.Text = sprintf('%d channels, %d samples (%.1f s) @ %g Hz\nWindow: %.2f - %.2f s', ...
            size(data, 1), n, n / fs, fs, t(1), t(end));
        drawnow limitrate
    end

    % =====================================================================
    % Export
    % =====================================================================
    function exportCSV()
        if isempty(data), return; end
        ensureCache();
        [file, folder] = uiputfile('filtered_eeg.csv', 'Export filtered channel');
        figure(fig);
        if isequal(file, 0), return; end
        t = ((0:size(data, 2) - 1) / fs).';
        writematrix([t, cache.filt(:)], fullfile(folder, file));
    end

    function exportPNG()
        if isempty(data), return; end
        [file, folder] = uiputfile('eeg_plots.png', 'Save plots');
        figure(fig);
        if isequal(file, 0), return; end
        exportapp(fig, fullfile(folder, file));
    end

    function setControlsEnabled(tf)
        for c = [edFs ddCh edLo edHi ddNotch edWin sldPos chkDC btnPlay ddSpd btnCsv btnPng]
            c.Enable = tf;
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function [y, msg] = applyFilters(x, fs, lo, hi, notch)
    msg = '';
    nyq = fs / 2;
    y = x;
    if hi >= nyq, hi = nyq * 0.99; end
    if lo > 0 && lo < hi
        y = bandpassSOS(y, fs, lo, hi);
    elseif lo >= hi
        msg = 'Band-pass low cutoff must be below the high cutoff; band-pass skipped.';
    end
    if notch > 0
        if notch + 2 < nyq
            [z, p, k] = butter(2, [notch - 1, notch + 1] / nyq, 'stop');
            y = filtfilt(zp2sos(z, p, k), 1, y);
        else
            msg = strtrim([msg ' Notch frequency is too close to Nyquist; notch skipped.']);
        end
    end
end

function y = bandpassSOS(x, fs, lo, hi)
    nyq = fs / 2;
    [z, p, k] = butter(4, [lo hi] / nyq, 'bandpass');
    y = filtfilt(zp2sos(z, p, k), 1, x);
end

function a = bandArea(f, pxx, r)
    m = f >= r(1) & f <= r(2);
    a = trapz(f(m), pxx(m));
end
