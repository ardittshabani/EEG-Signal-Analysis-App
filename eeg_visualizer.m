function eeg_visualizer()
    % Main GUI figure
    fig = uifigure('Name', 'EEG Signal Visualizer', 'Position', [80, 80, 1200, 700]);

    % App data struct
    app = struct();
    app.eegData = [];
    app.sampleRate = 1048; % Default sample rate
    app.time = []; % Time vector (optional)
    app.isRealtime = false; % Realtime toggle

    % Grid layout
    grid = uigridlayout(fig, [4, 2]);
    grid.ColumnWidth = {'1x', '2x'};
    grid.RowHeight = {150, '1x', '1x', '1x'};

    % Controls panel
    controlPanel = uipanel(grid, 'Title', 'Controls');
    controlPanel.Layout.Row = 1;
    controlPanel.Layout.Column = 1;
    controlGrid = uigridlayout(controlPanel, [3, 1]);

    % Load button
    uibutton(controlGrid, 'Text', 'Load EEG Data (CSV)', 'ButtonPushedFcn', @(~, ~) loadEEG());

    % Realtime toggle button
    uibutton(controlGrid, 'Text', 'Start Realtime Visualization', 'ButtonPushedFcn', @(btn, ~) toggleRealtime(btn));

    % Channel selection dropdown
    uilabel(controlGrid, 'Text', 'Select Channel:');
    app.channelDropdown = uidropdown(controlGrid, 'Items', {}, 'ValueChangedFcn', @(~, ~) updatePlot());

    % EEG signal plots (Original and Filtered)
    app.axOriginalSignal = uiaxes(grid);
    app.axOriginalSignal.Layout.Row = 2;
    app.axOriginalSignal.Layout.Column = 1;
    app.axOriginalSignal.Title.String = 'Original EEG Signal';
    xlabel(app.axOriginalSignal, 'Time (s)');
    ylabel(app.axOriginalSignal, 'Amplitude');

    app.axFilteredSignal = uiaxes(grid);
    app.axFilteredSignal.Layout.Row = 3;
    app.axFilteredSignal.Layout.Column = 1;
    app.axFilteredSignal.Title.String = 'Filtered EEG Signal';
    xlabel(app.axFilteredSignal, 'Time (s)');
    ylabel(app.axFilteredSignal, 'Amplitude');

    % Frequency spectrum
    app.axFrequencySignal = uiaxes(grid);
    app.axFrequencySignal.Layout.Row = 4;
    app.axFrequencySignal.Layout.Column = 1;
    app.axFrequencySignal.Title.String = 'Frequency Spectrum';
    xlabel(app.axFrequencySignal, 'Frequency (Hz)');
    ylabel(app.axFrequencySignal, 'Amplitude');

    % EEG Bands
    bands = {'Delta', 'Theta', 'Alpha', 'Beta', 'Gamma'};
    app.bandAxes = gobjects(1, length(bands));
    for i = 1:length(bands)
        app.bandAxes(i) = uiaxes(grid);
        app.bandAxes(i).Layout.Row = i;
        app.bandAxes(i).Layout.Column = 2;
        app.bandAxes(i).Title.String = sprintf('%s Band', bands{i});
        xlabel(app.bandAxes(i), 'Time (s)');
        ylabel(app.bandAxes(i), 'Amplitude');
    end

    % Load EEG data from CSV file
    function loadEEG()
        [file, path] = uigetfile('*.csv', 'Select EEG Data File');
        if isequal(file, 0)
            uialert(fig, 'No file selected.', 'File Error');
            return;
        end

        try
            % Read the CSV file
            fullFilePath = fullfile(path, file);
            data = readmatrix(fullFilePath);
            disp(['Loaded file: ', fullFilePath]);

            % Check for time column
            if size(data, 2) > 1 && max(diff(data(:, 1))) < 1
                % First column is time
                app.time = data(:, 1);
                app.eegData = data(:, 2:end)';
            else
                % No time column
                app.time = [];
                app.eegData = data';
            end

            % Default sample rate if no time is present
            if isempty(app.time)
                app.sampleRate = 1048; % Default
            else
                app.sampleRate = 1 / mean(diff(app.time));
            end

            % Update dropdown with channel list
            numChannels = size(app.eegData, 1);
            app.channelDropdown.Items = arrayfun(@(x) sprintf('Channel %d', x), 1:numChannels, 'UniformOutput', false);

            % Plot the first channel by default
            app.channelDropdown.Value = app.channelDropdown.Items{1};
            updatePlot();
        catch ME
            uialert(fig, ['Error loading file: ', ME.message], 'File Error');
        end
    end

    % Toggle realtime visualization
    function toggleRealtime(btn)
        if app.isRealtime
            app.isRealtime = false;
            btn.Text = 'Start Realtime Visualization';
        else
            app.isRealtime = true;
            btn.Text = 'Stop Realtime Visualization';
            startRealtime();
        end
    end

    % Start realtime visualization
    function startRealtime()
        if isempty(app.eegData)
            uialert(fig, 'No EEG data loaded.', 'Data Error');
            app.isRealtime = false;
            return;
        end

        % Get the selected channel
        selectedChannel = app.channelDropdown.Value;
        channelIdx = str2double(extractAfter(selectedChannel, 'Channel '));
        signal = app.eegData(channelIdx, :);

        % Time vector
        if isempty(app.time)
            timeVec = (0:length(signal)-1) / app.sampleRate;
        else
            timeVec = app.time;
        end

        windowSize = app.sampleRate; % 1-second window
        for i = 1:windowSize:length(signal)-windowSize
            if ~app.isRealtime
                break;
            end

            % Extract current window
            currentSignal = signal(i:i+windowSize-1);
            currentTime = timeVec(i:i+windowSize-1);

            % Apply filters
            filteredSignal = applyFilters(currentSignal, app.sampleRate);
            [freq, magnitude] = fourier(filteredSignal, app.sampleRate);

            % Plot the original signal
            plot(app.axOriginalSignal, currentTime, currentSignal, 'b');
            
            % Plot the filtered signal
            plot(app.axFilteredSignal, currentTime, filteredSignal, 'r');

            % Plot the frequency domain signal
            plot(app.axFrequencySignal, freq, magnitude, 'g');

            % Update band plots
            updateBands(currentSignal, currentTime);
            pause(1); % Simulate real-time delay
        end
    end

    % Apply basic filters (e.g., bandpass filter)
    function filteredSignal = applyFilters(signal, sampleRate)
        % Bandpass filter (1-50 Hz)
        lowCutoff = 1; % Hz
        highCutoff = 50; % Hz
        [b, a] = butter(2, [lowCutoff, highCutoff] / (sampleRate / 2), 'bandpass');
        filteredSignal = filtfilt(b, a, signal);
    end

    % Update EEG band plots
    function updateBands(signal, time)
        % Frequency bands (Hz)
        bands = {
            [0.5, 4];  % Delta
            [4, 7];    % Theta
            [8, 13];   % Alpha
            [13, 30];  % Beta
            [30, 50];  % Gamma
        };

        for i = 1:length(bands)
            [b, a] = butter(2, bands{i} / (app.sampleRate / 2), 'bandpass');
            bandSignal = filtfilt(b, a, signal);
            plot(app.bandAxes(i), time, bandSignal, 'k');
        end
    end

    % Compute Fourier Transform
    function [freq, magnitude] = fourier(signal, sampleRate)
        n = length(signal);
        fftSignal = fft(signal);
        magnitude = abs(fftSignal(1:floor(n/2))); % Single-sided amplitude
        freq = (0:floor(n/2)-1) * (sampleRate / n); % Frequency vector
    end

    % Update plots
    function updatePlot()
        if isempty(app.eegData)
            return;
        end

        % Get the selected channel
        selectedChannel = app.channelDropdown.Value;
        channelIdx = str2double(extractAfter(selectedChannel, 'Channel '));
        signal = app.eegData(channelIdx, :);

        % Time vector
        if isempty(app.time)
            timeVec = (0:length(signal)-1) / app.sampleRate;
        else
            timeVec = app.time;
        end

        % Apply filters
        filteredSignal = applyFilters(signal, app.sampleRate);
        [freq, magnitude] = fourier(signal, app.sampleRate);

        % Plot the original signal
        plot(app.axOriginalSignal, timeVec, signal, 'b');

        % Plot the filtered signal
        plot(app.axFilteredSignal, timeVec, filteredSignal, 'r');

        % Plot the frequency domain signal
        plot(app.axFrequencySignal, freq, magnitude, 'g');

        % Update band plots
        updateBands(signal, timeVec);
    end
end
