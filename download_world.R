library(httr)

ua <- "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36"

now_utc <- as.POSIXct(format(Sys.time(), tz = "UTC"), tz = "UTC")
date_folder <- format(now_utc, "%Y-%m-%d")
date_tag <- format(now_utc, "%Y%m%d")
time_tag <- format(now_utc, "%Y%m%d_%H%M")

base_dir <- file.path("world_maps", date_folder)
dir.create(base_dir, recursive = TRUE, showWarnings = FALSE)

log_file <- file.path(base_dir, "download_log.txt")
cat("Start:", format(now_utc, "%Y-%m-%d %H:%M:%S"), "\n", file = log_file, append = TRUE)

countries <- character(0)
filenames <- character(0)
urls <- character(0)

# 1. Тайвань (CWA — приземный синоптический анализ Восточной Азии)
countries <- c(countries, "Taiwan_CWA")
filenames <- c(filenames, paste0(time_tag, "_Taiwan_CWA_Surface.pdf"))
urls <- c(urls, paste0("https://", "www.", "cwa.gov.tw/Data/fcst_img/SFC01.pdf"))

# 2. Франция (приземный синоптический анализ с фронтами и изобарами)
countries <- c(countries, "France_Analysis")
filenames <- c(filenames, paste0(time_tag, "_France_Surface_Analysis.gif"))
urls <- c(urls, paste0("https://", "meteocentre.", "com/analysis/local/fr.gif"))

# 3. Великобритания (UK Met Office — только полноразмерный приземный анализ ppva.png)
uk_page <- paste0("https://", "www.", "weathercharts.org/ukmomslp.htm")
uk_resp <- tryCatch(GET(uk_page, user_agent(ua), timeout(20)), error = function(e) NULL)
if (!is.null(uk_resp) && status_code(uk_resp) == 200) {
  uk_html <- content(uk_resp, as = "text", encoding = "UTF-8")
  uk_imgs <- unique(regmatches(uk_html, gregexpr('https?://[^"]+/ppva\\.png', uk_html))[[1]])
  if (length(uk_imgs) > 0) {
    countries <- c(countries, "UK_MetOffice")
    filenames <- c(filenames, paste0(time_tag, "_UK_MetOffice_Surface_Analysis.png"))
    urls <- c(urls, uk_imgs[1])
  }
}

# 4. Индия (IMD RSMC New Delhi — приземный анализ за 00 UTC и 12 UTC)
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

downloaded <- 0

for (i in seq_along(urls)) {
  country_dir <- file.path(base_dir, countries[i])
  dir.create(country_dir, recursive = TRUE, showWarnings = FALSE)
  dest <- file.path(country_dir, filenames[i])
  
  if (file.exists(dest) && file.size(dest) > 0) next
  
  res <- tryCatch(
    GET(
      urls[i],
      user_agent(ua),
      config(ssl_verifypeer = FALSE),
      write_disk(dest, overwrite = TRUE),
      timeout(30)
    ),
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
