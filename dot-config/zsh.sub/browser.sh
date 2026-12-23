# alias browser='google-chrome'
alias browser='firefox-developer-edition'

google() {
    browser --new-window "https://www.google.com/search?q=$1"
    exit
}
youtube() {
    if [ -z "$1" ]; then
        browser --new-window "https://www.youtube.com"
        exit
    fi

    browser --new-window "https://www.youtube.com/results?search_query=$1"
    exit
}
pacsearch() {
    browser --new-window "https://archlinux.org/packages/?sort=&q=$1&maintainer=&flagged="
    browser "https://aur.archlinux.org/packages?O=0&SeB=nd&K=$1&outdated=&SB=n&SO=a&PP=50&submit=Go"
    exit
}
figma() {
    browser --new-window "https://www.figma.com/files/recents"
    exit
}
excalidraw() {
    browser --new-window "https://excalidraw.com/"
    exit
}
alias xc='excalidraw'
discord() {
    browser --new-window "https://discord.com/channels/1071395189219938354/1071395190016843912"
    exit
}

google_gmail() {
    browser --new-window "https://www.gmail.com"
    exit
}
google_calendar() {
    browser --new-window "https://calendar.google.com/calendar/u/0/r/month"
    exit
}
google_drive() {
    browser --new-window "https://drive.google.com/drive/my-drive"
    exit
}
google_tasks() {
    browser --new-window "https://tasks.google.com/embed/?origin=https://calendar.google.com"
    exit
}
google_keep() {
    browser --new-window "https://keep.google.com"
    exit
}
google_docs_new() {
    browser --new-window "https://docs.new"
    exit
}
google_sheet_new() {
    # browser --new-window "https://sheet.new"
    browser --new-window "https://docs.google.com/spreadsheets/u/0/"
    exit
}
google_notebooklm() {
    browser --new-window "https://notebooklm.google.com/"
    exit
}

alias G='G_services'
G_services() {
    local services choices browser_cmd
    typeset -A services=(
        ["1.Mail"]="https://www.gmail.com"
        ["2.Calendar"]="https://calendar.google.com/calendar/u/0/r/month"
        ["3.Tasks"]="https://tasks.google.com/embed/?origin=https://calendar.google.com"
        ["4.Keep"]="https://keep.google.com"
        ["5.Drive"]="https://drive.google.com/drive/my-drive"
        ["-.Docs"]="https://docs.new"
        ["-.Sheet"]="https://docs.google.com/spreadsheets/u/0/"
        ["-.Hwp"]="https://hwp.polarisoffice.com"
        ["-.notebookLM"]="https://notebooklm.google.com/"
        ["-.All"]="all"
    )

    # 순서를 정의하는 인덱스 배열
    local order=("1.Mail" "2.Calendar" "3.Tasks" "4.Keep" "5.Drive" "-.Docs" "-.Sheet" "-.Hwp" "-.notebookLM" "-.All")

    # fzf를 사용하여 서비스 선택
    choices=$(for i in "${order[@]}"; do echo "$i"; done | fzf --padding 20% --reverse --multi --bind 'tab:toggle-down' --bind 'shift-tab:toggle-up' --header='')

    # 선택된 서비스에 따라 해당 서비스를 확인
    for choice in $choices; do
        if [[ "$choice" == "-.All" ]]; then
            # 'All Services'가 선택되면 모든 서비스를 실행
            for key in "${!services[@]}"; do
                if [[ "${services[$key]}" != "all" ]] && ! [[ "$key" == "-.Docs" || "$key" == "-.Sheet" ]]; then
                    browser --new-window "${services[$key]}"
                fi
            done
        elif [[ -n "${services[$choice]}" ]]; then
            browser --new-window "${services[$choice]}"
        else
            echo "No valid service selected or invalid option."
        fi
    done

    exit
}
