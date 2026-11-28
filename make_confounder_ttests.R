# Confounder t-tests: young per year, pregnancy length, nursing length
# Question: at the same body size, do vertebrate-eaters and omnivores
#           differ from herbivores?
# Put this script and mammals.db in the same folder, hit Source,
# and pick mammals.db when the window pops up.
# Saves: confounder_ttests.csv

if (!require(RSQLite)) install.packages("RSQLite")
if (!require(PNC)) install.packages("PNC")
library(RSQLite)
library(PNC)

db_file <- file.choose()
setwd(dirname(db_file))

# ---------- load my database ----------
con <- dbConnect(SQLite(), db_file)
mydata <- dbGetQuery(con, "
  SELECT t.*, d.diet_detailed
  FROM species_traits t
  JOIN species_diet d ON t.species_id = d.species_id
  WHERE d.diet_detailed IN ('herbivore', 'carnivore_vertebrate', 'omnivore')
")
dbDisconnect(con)

# ---------- add 3 columns from COMBINE (Soria et al. 2021) ----------
# these are not stored in mammals.db; they are loaded from the PNC package
data(COMBINE)
extra <- COMBINE[, c("species", "litters_per_year_n", "gestation_length_d", "weaning_age_d")]
mydata <- merge(mydata, extra, by.x = "species_name", by.y = "species", all.x = TRUE)

# young per year = litter size x litters per year
mydata$young_per_year <- mydata$litter_size_n * mydata$litters_per_year_n

# ---------- the test ----------
# Each comparison is done separately (group vs herbivores):
# step 1: fit one line of log10(variable) vs log10(body mass) through the 2 groups
# step 2: residual = how far each species is above/below that line
#         (positive = more than expected for its body size)
# step 3: Welch t-test on residuals, group vs herbivores
results <- data.frame()
size_corrected_ttest <- function(column, label, group, group_label) {
  d <- mydata[mydata$diet_detailed %in% c(group, "herbivore") &
              !is.na(mydata[[column]]) & mydata[[column]] > 0, ]
  d$res <- resid(lm(log10(d[[column]]) ~ log10(d$adult_mass_g)))
  grp  <- d$res[d$diet_detailed == group]
  herb <- d$res[d$diet_detailed == "herbivore"]
  r <- t.test(grp, herb)
  cat("\n=====", label, ":", group_label, "vs herbivores =====\n")
  cat("species:", group_label, "=", length(grp), ", herbivores =", length(herb), "\n")
  cat(group_label, "are", round(10^(mean(grp) - mean(herb)), 2),
      "x herbivores at the same body size\n")
  print(r)
  results <<- rbind(results, data.frame(
    variable = label,
    comparison = paste(group_label, "vs herbivores"),
    n_group = length(grp), n_herbivores = length(herb),
    times_herbivores = round(10^(mean(grp) - mean(herb)), 2),
    t = round(unname(r$statistic), 2), df = round(unname(r$parameter), 1),
    p_value = signif(r$p.value, 2)))
}

for (g in list(c("carnivore_vertebrate", "Vertebrate-eaters"),
               c("omnivore", "Omnivores"))) {
  size_corrected_ttest("young_per_year", "Young per year", g[1], g[2])
  size_corrected_ttest("gestation_length_d", "Pregnancy length (days)", g[1], g[2])
  size_corrected_ttest("weaning_age_d", "Nursing length (days to weaning)", g[1], g[2])
}

write.csv(results, "confounder_ttests.csv", row.names = FALSE)
print(results)
cat("done - saved in:", getwd(), "\n")
