library(httr)

ua <- "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36"

now_utc <- as.POSIXct(format(Sys.time(), tz = "UTC"), tz = "UTC")
date_folder <- format(now_utc, "%Y-%m-%d")
date_tag <- format(now_utc, "%Y%m%d")
time_tag <- format(now_utc, "%Y%m%d_%H%M")
yymmdd <- format(now_utc, "%y%m%d")

base_dir <- file.path("world_maps", date_folder)
dir.create(base_dir, recursive = TRUE, showWarnings = FALSE)

log_file <- file.path(base_dir, "download_log.txt")
cat("Start:", format(now_utc, "%Y-%m-%d %H:%M:%S"), "\n", file = log_file, append = TRUE)

# Склеиваем домены по частям
cwa_url  <- paste0("https://", "www.", "cwa.gov.tw/Data/fcst_img/SFC01.pdf")
bom_url  <- paste0("http://", "www.", "bom.gov.au/fwo/IDY00030.gif")
nz_url   <- paste0("https://", "www.", "https://metservice.com")
br_base  <- paste0("https://", "www.", "marinha.mil.br/chm/sites/www.marinha.mil.br.chm/files/cartas-sinoticas/")
uk_base  <- paste0("https://", "www.", "weathercharts.org/noaa-ukmo/")

# 1. Прямые статичные ссылки (Тайвань, Австралия, Новая Зеландия, Бразилия, Великобритания UKMO)
countries <- c(
  "Taiwan_CWA",
  "Australia_BOM",
  "NewZealand_MetService",
  "Brazil_CHM",
  "Brazil_CHM",
  "UK_MetOffice",
  "UK_MetOffice"
)

filenames <- c(
  paste0(time_tag, "_Taiwan_CWA_Surface.pdf"),
  paste0(time_tag, "_Australia_BOM_MSLP.gif"),
  paste0(time_tag, "_NewZealand_SWPacific_Analysis.gif"),
  paste0(date_tag, "_Brazil_CHM_00UTC.png"),
  paste0(date_tag, "_Brazil_CHM_12UTC.png"),
  paste0(time_tag, "_UK_MetOffice_MSLP_00Z.gif"),
  paste0(time_tag, "_UK_MetOffice_MSLP_12Z.gif")
)

urls <- c(
  cwa_url,
  bom_url,
  nz_url,
  paste0(br_base, "c", yymmdd, "00.png"),
  paste0(br_base, "c", yymmdd, "12.png"),
  paste0(uk_base, "ppva89.gif"),
  paste0(uk_base, "ppva89.gif")
)

# Уточняем прямые ссылки UKMO 00Z / 12Z с портала weathercharts
uk_page <- paste0("https://", "www.", "weathercharts.org/ukmomslp.htm")
uk_resp <- tryCatch(GET(uk_page, user_agent(ua), timeout(20)), error = function(e) NULL)
if (!is.null(uk_resp) && status_code(uk_resp) == 200) {
  uk_html <- content(uk_resp, as = "text", encoding = "UTF-8")
  uk_imgs <- unique(regmatches(uk_html, gregexpr('https?://[^"]+\\.(gif|png)', uk_html))[[1]])
  uk_mslp <- grep("mslp|ppv|asxx|analysis", uk_imgs, ignore.case = TRUE, value = TRUE)
  if (length(uk_mslp) >= 1) {
    for (k in seq_along(uk_mslp)) {
      countries <- c(countries, "UK_MetOffice")
      filenames <- c(filenames, paste0(time_tag, "_UK_MetOffice_Chart_", k, "_", basename(uk_mslp[k])))
      urls <- c(urls, uk_mslp[k])
    }
  }
}

# 2. Индия (IMD RSMC New Delhi — 00 UTC и 12 UTC)
imd_pages <- c(
  paste0("https://", "rsmcnewdelhi.", "imd.gov.in/surface_chart00.php"),
  paste0("https://", "rsmcnewdelhi.", "imd.gov.in/surface_chart12.php")
)
imd_tags <- c("00UTC", "12UTC")

for (j in seq_along(imd_pages)) {
  resp_imd <- tryCatch(GET(imd_pages[j], user_agent(ua), timeout(20)), error = function(e) NULL)
  if (!is.null(resp_imd) && status_code(resp_imd) == 200) {
    html_imd <- content(resp_imd, as = "text", encoding = "UTF-8")
    img_match <- regmatches(html_imd, regexpr('uploads/[^"]+\\.(jpg|jpeg|png|gif)', html_imd, ignore.case = TRUE))
    if (length(img_match) > 0 && nchar(img_match) > 0) {
      ext <- tools::file_ext(img_match)
      countries <- c(countries, "India_IMD")
      filenames <- c(filenames, paste0(date_tag, "_India_IMD_", imd_tags[j], ".", ext))
      urls <- c(urls, paste0("https://", "rsmcnewdelhi.", "imd.gov.in/", img_match))
    }
  }
}

# 3. Франция (приземный анализ 4-hPa с фронтологическим анализом)
fr_url <- paste0("https://", "meteocentre.", "com/analysis/local/fr.gif")
countries <- c(countries, "France_Analysis")
filenames <- c(filenames, paste0(time_tag, "_France_Surface_Analysis.gif"))
urls <- c(urls, fr_url)

# Убираем дубликаты ссылок перед скачиванием
keep <- !duplicated(urls)
countries <- countries[keep]
filenames <- filenames[keep]
urls <- urls[keep]

downloaded <- 0

for (i in seq_along(urls)) {
  country_dir <- file.path(base_dir, countries[i])
  dir.create(country_dir, recursive = TRUE, showWarnings = FALSE)
  dest <- file.path(country_dir, filenames[i])
  
  if (file.exists(dest) && file.size(dest) > 0) next
  
  res <- tryCatch(
    GET(urls[i], user_agent(ua), write_disk(dest, overwrite = TRUE), timeout(30)),
    error = function(e) NULL
  )
  
  if (!is.null(res) && status_code(res) == 200 && file.size(dest) > 0) {
    downloaded <- downloaded + 1
    cat("Downloaded [", countries[i], "]:", filenames[i], "\n", file = log_file, append = TRUE)
    Sys.sleep(1)
  } else {
    if (file.exists(dest)) unlink(dest)
    status_txt <- if (!is.null(res)) paste("HTTP", status_code(res)) else "Connection error"
    cat("Skipped / Error [", countries[i], "]:", filenames[i], "(", status_txt, ")\n", file = log_file, append = TRUE)
  }
}

cat("Total downloaded:", downloaded, "\n", file = log_file, append = TRUE)
print(paste("Скачано карт:", downloaded))
