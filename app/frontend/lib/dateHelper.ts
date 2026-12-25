export function defaultHorizon(date: string): Date {
  const d = new Date(date)
  const day = d.getDate()
  d.setDate(1)
  d.setMonth(d.getMonth() + 12)
  const maxDay = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate()
  d.setDate(Math.min(day, maxDay))
  return d
}

class DateHelper {
  date_time: Date

  constructor(date_time: any) {
    try {
      if (date_time != null && date_time.date_time != null) {
        this.date_time = date_time.date_time;
      } else if (date_time != null && typeof date_time.getTime === 'function') {
        this.date_time = new Date(date_time);
      } else if (date_time != null) {
        const date_time_split = String(date_time).split("T");
        if (date_time_split.length > 1) {
          const date = date_time_split[0].split("-");
          const time = date_time_split[1].split(":");
          this.date_time = new Date(Number(date[0]), Number(date[1]) - 1, Number(date[2]), Number(time[0]), Number(time[1]), Number(time[2].split("+")[0]));
        } else if (/^\d{4}-\d{2}-\d{2}$/.test(date_time_split[0])) {
          const date = date_time_split[0].split("-");
          this.date_time = new Date(parseInt(date[0]), parseInt(date[1]) - 1, parseInt(date[2]));
        } else {
          this.date_time = new Date(parseInt(date_time));
        }
      } else {
        this.date_time = new Date();
      }
    } catch (e) {
      console.error(e);
      this.date_time = new Date();
    }
  }

  toDDMMYYYY(): string {
    return this.date_time.getDate() + "/" + (this.date_time.getMonth() + 1) + "/" + this.date_time.getFullYear();
  }

  dateRepeatPreview(interval_repeat: any, type_repeat: any, week_repeat: any, wday_repeat: any, last_date_repeat: any, day_of_month_repeat: any = ''): DateHelper[] {
    if (!(interval_repeat > 0)) return [];
    let final_repeat;
    if (type_repeat === "1") {
      final_repeat = interval_repeat;
    } else if (type_repeat === "2") {
      final_repeat = interval_repeat * 7;
    } else {
      final_repeat = interval_repeat;
    }

    const results: DateHelper[] = [];
    let i = 1;

    while (true) {
      const start_date_parse = new Date(this.date_time);
      if (type_repeat === "3" && day_of_month_repeat !== '') {
        this.dayOfMonthExact(start_date_parse, final_repeat * i, parseInt(day_of_month_repeat));
      } else if (type_repeat === "3" && week_repeat !== "" && wday_repeat !== "") {
        this.dayInMonth(start_date_parse, final_repeat * i, week_repeat, wday_repeat);
      } else {
        if (type_repeat === "3") { break; }
        start_date_parse.setDate(start_date_parse.getDate() + final_repeat * i);
        if (type_repeat === "2") {
          if (wday_repeat === "") { break; }
          while (start_date_parse.getDay() !== parseInt(wday_repeat)) {
            start_date_parse.setDate(start_date_parse.getDate() + 1);
          }
        }
      }
      i = i + 1;
      if (start_date_parse > last_date_repeat) { break; }
      results.push(new DateHelper(start_date_parse));
    }

    return results;
  }

  dayOfMonthExact(date: Date, interval_months: number, day_of_month: number): void {
    date.setDate(1);
    date.setMonth(date.getMonth() + interval_months);
    const maxDay = new Date(date.getFullYear(), date.getMonth() + 1, 0).getDate();
    date.setDate(Math.min(day_of_month, maxDay));
  }

  dayInMonth(date: Date, interval_repeat: number, week_repeat: any = 1, wday_repeat: any = 0): null {
    date.setDate(1);
    date.setMonth(date.getMonth() + interval_repeat);
    const month = date.getMonth();
    while (parseInt(wday_repeat) !== date.getDay()) {
      date.setDate(date.getDate() + 1);
    }
    const day = date.getDate() + (7 * (week_repeat - 1));
    date.setDate(day);
    if (day > 28) {
      while (month !== date.getMonth() || date.getDay() !== parseInt(wday_repeat)) {
        date.setDate(date.getDate() - 7);
      }
    }
    return null;
  }

  static valueAsDate(input_id: string): Date | null {
    const input = document.getElementById(input_id) as HTMLInputElement | null;
    if (!input || input.value == null || input.value.trim() === '' || input.valueAsDate == null) {
      return null;
    }
    return input.valueAsDate;
  }
}

export default DateHelper;
